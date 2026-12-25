import SwiftUI
import AppKit

enum Outcome {
    case page(PageItem)
    case blank
    case failed
}

@MainActor
final class AppModel: ObservableObject {
    static let shared = AppModel()

    @Published var settings: ScanSettings { didSet { persist() } }
    @Published var customPresets: [Preset] { didSet { persist() } }
    @Published var saveDirectory: URL { didSet { persist() } }
    @Published var fileName: String = defaultFileName()

    @Published var pages: [PageItem] = []
    @Published var isScanning = false
    @Published var isSaving = false
    @Published var progressText = ""
    @Published var notice: String?
    @Published var scannerConnected = false
    @Published var alertInfo: AlertInfo?
    @Published var previewID: UUID?
    @Published var ocrReady = false
    @Published private var ocrWaiting = false

    /// Fortschritt, oder der Grund der Wartezeit, wenn macOS die Texterkennung noch einrichtet
    var statusText: String {
        ocrWaiting && !ocrReady
            ? t("Nur beim ersten Scan: Die Texterkennung muss eingerichtet werden, ca. 1 Minute …", "First scan only: Setting up text recognition, about 1 minute…")
            : progressText
    }

    /// Führt eine Arbeit aus, die die Texterkennung braucht. Dauert die Einrichtung länger, erscheint der Hinweis.
    private func withOCRHint<T>(_ needed: Bool, _ work: () async throws -> T) async rethrows -> T {
        guard needed, !ocrReady else { return try await work() }
        let timer = Task { try await Task.sleep(nanoseconds: 2_000_000_000); ocrWaiting = true }
        defer { timer.cancel(); ocrWaiting = false }
        return try await work()
    }

    let workDir: URL
    private var currentRun: ScanRun?
    private var scanTask: Task<Void, Never>?
    private let defaults = UserDefaults.standard

    init() {
        let d = UserDefaults.standard
        if let data = d.data(forKey: "settings.v2"), let s = try? JSONDecoder().decode(ScanSettings.self, from: data) {
            settings = s
        } else {
            settings = ScanSettings()
        }
        if let data = d.data(forKey: "presets.v1"), let p = try? JSONDecoder().decode([Preset].self, from: data) {
            customPresets = p
        } else {
            customPresets = []
        }
        if let path = d.string(forKey: "saveDirectory.v1"), FileManager.default.fileExists(atPath: path) {
            saveDirectory = URL(fileURLWithPath: path)
        } else {
            saveDirectory = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask)[0]
        }
        workDir = FileManager.default.temporaryDirectory.appendingPathComponent("ScannerP208II-" + UUID().uuidString)
        try? FileManager.default.createDirectory(at: workDir, withIntermediateDirectories: true)
        startPolling()
        Task.detached(priority: .utility) {
            Imaging.warmUp()
            await MainActor.run { AppModel.shared.ocrReady = true }
        }
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(settings) { defaults.set(data, forKey: "settings.v2") }
        if let data = try? JSONEncoder().encode(customPresets) { defaults.set(data, forKey: "presets.v1") }
        defaults.set(saveDirectory.path, forKey: "saveDirectory.v1")
    }

    func cleanup() {
        try? FileManager.default.removeItem(at: workDir)
    }

    // MARK: Scannerstatus

    private func startPolling() {
        Task { [weak self] in
            while true {
                let connected = await Task.detached { ScannerCLI.isConnected() }.value
                guard let self else { return }
                if self.scannerConnected != connected { self.scannerConnected = connected }
                try? await Task.sleep(nanoseconds: 3_000_000_000)
            }
        }
    }

    // MARK: Voreinstellungen

    var allPresets: [Preset] { Preset.builtins + customPresets }

    var currentPresetName: String? {
        allPresets.first(where: { $0.settings == settings })?.name
    }

    func apply(_ preset: Preset) { settings = preset.settings }

    func saveCurrentAsPreset(named name: String) {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty, !Preset.builtins.contains(where: { $0.name == n }) else { return }
        customPresets.removeAll { $0.name == n }
        customPresets.append(Preset(name: n, settings: settings))
    }

    func deletePreset(_ p: Preset) { customPresets.removeAll { $0.name == p.name } }

    // MARK: Scannen

    func startScan() {
        guard !isScanning, !isSaving else { return }
        notice = nil
        scanTask = Task { await runScan() }
    }

    func cancelScan() {
        currentRun?.cancel()
        scanTask?.cancel()
    }

    private func runScan() async {
        isScanning = true
        progressText = t("Suche Scanner …", "Looking for scanner…")
        defer {
            isScanning = false
            progressText = ""
            currentRun = nil
        }
        let s = settings
        var scannedFiles = 0
        var blanks = 0
        var cancelled = false
        do {
            let device = try await Task.detached { try ScannerCLI.findDevice() }.value
            let batchDir = workDir.appendingPathComponent("scan-" + UUID().uuidString)
            try FileManager.default.createDirectory(at: batchDir, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: batchDir) }

            let run = ScanRun()
            currentRun = run
            try run.start(arguments: ScannerCLI.arguments(for: s, device: device, outDir: batchDir))
            progressText = t("Scanne …", "Scanning…")

            let pair = s.duplex && s.swapPairs
            var results: [Int: Outcome] = [:]
            var cursor = 1
            var next = 1
            let work = workDir
            while true {
                let finished = run.finished
                let file = batchDir.appendingPathComponent(String(format: "s%03d.png", next))
                let after = batchDir.appendingPathComponent(String(format: "s%03d.png", next + 1))
                let exists = FileManager.default.fileExists(atPath: file.path)
                if exists && (finished || FileManager.default.fileExists(atPath: after.path)) {
                    progressText = t("Verarbeite Seite \(next) …", "Processing page \(next)…")
                    let outcome = await withOCRHint(s.autoRotate) {
                        await Task.detached(priority: .userInitiated) {
                            AppModel.process(file, settings: s, workDir: work)
                        }.value
                    }
                    results[next] = outcome
                    scannedFiles += 1
                    next += 1
                    blanks += drain(&results, cursor: &cursor, pair: pair, final: false)
                    progressText = t("Scanne …", "Scanning…")
                } else if finished && !exists {
                    break
                } else {
                    try? await Task.sleep(nanoseconds: 250_000_000)
                }
                if Task.isCancelled { run.cancel(); cancelled = true }
            }
            blanks += drain(&results, cursor: &cursor, pair: pair, final: true)

            if !cancelled {
                if let msg = ScannerCLI.friendlyError(run.stderrText, scannedPages: scannedFiles) {
                    alertInfo = AlertInfo(title: t("Scan nicht abgeschlossen", "Scan not completed"), text: msg)
                }
            }
        } catch {
            alertInfo = AlertInfo(title: t("Scan nicht möglich", "Cannot scan"), text: error.localizedDescription)
        }
        if scannedFiles > 0 {
            if blanks == scannedFiles {
                notice = t("Alle Seiten waren leer und wurden verworfen", "All pages were blank and discarded")
            } else if blanks > 0 {
                notice = blanks == 1 ? t("1 leere Seite verworfen", "1 blank page discarded") : t("\(blanks) leere Seiten verworfen", "\(blanks) blank pages discarded")
            }
        }
    }

    /// Hängt fertige Seiten in der richtigen Reihenfolge an. Gibt die Zahl verworfener Leerseiten zurück.
    private func drain(_ results: inout [Int: Outcome], cursor: inout Int, pair: Bool, final: Bool) -> Int {
        var blanks = 0
        func add(_ o: Outcome) {
            switch o {
            case .page(let p): pages.append(p)
            case .blank: blanks += 1
            case .failed: break
            }
        }
        if pair {
            while let a = results[cursor], let b = results[cursor + 1] {
                add(b); add(a)
                results[cursor] = nil; results[cursor + 1] = nil
                cursor += 2
            }
        } else {
            while let a = results[cursor] {
                add(a)
                results[cursor] = nil
                cursor += 1
            }
        }
        if final {
            for k in results.keys.sorted() { if let o = results[k] { add(o) } }
            results = [:]
        }
        return blanks
    }

    /// Bearbeitet eine gescannte Seite (läuft im Hintergrund).
    nonisolated static func process(_ file: URL, settings s: ScanSettings, workDir: URL) -> Outcome {
        guard var cg = Imaging.load(file) else { return .failed }
        try? FileManager.default.removeItem(at: file)
        if s.paper == .auto, let r = Imaging.detectPaper(cg), let cropped = cg.cropping(to: r) { cg = cropped }
        if s.cleanBackground || s.color == .bw {
            cg = Imaging.clean(cg, threshold: s.color == .bw)
        }
        cg = Imaging.removeEdgeLines(cg)
        if s.skipBlank && Imaging.isBlank(cg) { return .blank }
        if s.autoRotate, let o = Imaging.uprightOrientation(cg) {
            cg = Imaging.apply(o, to: cg)
        }
        if s.straighten {
            let d = Imaging.detectSkew(cg)
            if d != 0 { cg = Imaging.straightenExpanding(cg, degrees: d) }
        }
        let out = workDir.appendingPathComponent(UUID().uuidString + ".png")
        do { try Imaging.write(cg, to: out, type: .png) } catch { return .failed }
        let th = Imaging.thumbnail(cg, maxSide: 520)
        return .page(PageItem(url: out, dpi: s.dpi, thumb: th, thumbFull: th, thumbBase: th,
                                  pixelSize: CGSize(width: cg.width, height: cg.height)))
    }

    // MARK: Seiten bearbeiten

    func rotate(_ id: UUID, by delta: Int) {
        guard let i = pages.firstIndex(where: { $0.id == id }) else { return }
        pages[i].turns = ((pages[i].turns + delta) % 4 + 4) % 4
        if let cg = pages[i].thumbBase.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            let r = Imaging.rotate(cg, turns: delta)
            pages[i].thumbBase = NSImage(cgImage: r, size: NSSize(width: r.width, height: r.height))
        }
        if let c = pages[i].crop { pages[i].crop = c.rotatedQuarter(delta) }
        rebuildThumbs(i)
    }

    func setCrop(_ id: UUID, _ r: CGRect) {
        guard let i = pages.firstIndex(where: { $0.id == id }) else { return }
        let full = r.minX < 0.003 && r.minY < 0.003 && r.width > 0.994 && r.height > 0.994
        pages[i].crop = full ? nil : r
        rebuildThumbs(i)
    }

    /// Stellt die Seite gerade. `degrees` ist der gesamte Feindrehwinkel (positiv = gegen den Uhrzeigersinn).
    func setAngle(_ id: UUID, _ degrees: Double) {
        guard let i = pages.firstIndex(where: { $0.id == id }) else { return }
        var a = degrees.truncatingRemainder(dividingBy: 360)
        if abs(a) < 0.01 { a = 0 }
        pages[i].angle = a
        pages[i].crop = nil     // der Zuschnitt bezieht sich auf das gerade gestellte Bild
        rebuildThumbs(i)
    }

    private func rebuildThumbs(_ i: Int) {
        guard let base = pages[i].thumbBase.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return }
        let st = pages[i].angle == 0 ? base : Imaging.straighten(base, degrees: pages[i].angle)
        pages[i].thumbFull = NSImage(cgImage: st, size: NSSize(width: st.width, height: st.height))
        let shown = pages[i].crop.map { Imaging.crop(st, normalized: $0) } ?? st
        pages[i].thumb = NSImage(cgImage: shown, size: NSSize(width: shown.width, height: shown.height))
    }

    func delete(_ id: UUID) {
        if let p = pages.first(where: { $0.id == id }) { try? FileManager.default.removeItem(at: p.url) }
        pages.removeAll { $0.id == id }
    }

    func discardAll() {
        for p in pages { try? FileManager.default.removeItem(at: p.url) }
        pages = []
        notice = nil
    }

    func move(_ idString: String?, before target: UUID) {
        guard let idString, let id = UUID(uuidString: idString), id != target,
              let from = pages.firstIndex(where: { $0.id == id }),
              let to = pages.firstIndex(where: { $0.id == target }) else { return }
        let item = pages.remove(at: from)
        let dest = pages.firstIndex(where: { $0.id == target }) ?? to
        pages.insert(item, at: dest)
    }

    func moveToEnd(_ idString: String?) {
        guard let idString, let id = UUID(uuidString: idString),
              let from = pages.firstIndex(where: { $0.id == id }) else { return }
        pages.append(pages.remove(at: from))
    }

    // MARK: Speichern

    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.directoryURL = saveDirectory
        panel.prompt = t("Auswählen", "Choose")
        if panel.runModal() == .OK, let url = panel.url { saveDirectory = url }
    }

    func save() {
        guard !pages.isEmpty, !isSaving, !isScanning else { return }
        isSaving = true
        progressText = t("Speichere …", "Saving…")
        let items = pages
        let s = settings
        let dir = saveDirectory
        var name = fileName
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        for e in ["pdf", "jpg", "jpeg", "png"] where name.lowercased().hasSuffix("." + e) {
            name = String(name.dropLast(e.count + 1))
        }
        if name.isEmpty { name = defaultFileName() }
        let finalName = name
        Task {
            do {
                let urls = try await withOCRHint(s.format == .pdf && s.ocr) { try await Task.detached(priority: .userInitiated) { () -> [URL] in
                    try Exporter.export(pages: items, settings: s, baseName: finalName, dir: dir) { i, n in
                        Task { @MainActor in
                            AppModel.shared.progressText = t("Speichere Seite \(i) von \(n) …", "Saving page \(i) of \(n)…")
                        }
                    }
                }.value }
                for p in items { try? FileManager.default.removeItem(at: p.url) }
                pages = []
                notice = nil
                fileName = defaultFileName()
                NSWorkspace.shared.activateFileViewerSelecting(urls)
            } catch {
                alertInfo = AlertInfo(title: t("Speichern nicht möglich", "Cannot save"), text: error.localizedDescription)
            }
            isSaving = false
            progressText = ""
        }
    }
}
