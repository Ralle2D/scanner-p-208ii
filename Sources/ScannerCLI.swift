import Foundation

/// Ruft das SANE-Programm `scanimage` auf.
enum ScannerCLI {
    /// Eingepacktes SANE im App-Ordner (eigenständige Version), sonst Homebrew.
    static let bundledRoot: String? = {
        guard let r = Bundle.main.resourceURL?.appendingPathComponent("sane") else { return nil }
        return FileManager.default.isExecutableFile(atPath: r.appendingPathComponent("bin/scanimage").path) ? r.path : nil
    }()
    static let bin = (bundledRoot.map { $0 + "/bin/scanimage" }) ?? "/opt/homebrew/bin/scanimage"

    /// Umgebung für scanimage: im eingepackten Fall zeigen die Pfade in die App.
    static var environment: [String: String]? {
        guard let r = bundledRoot else { return nil }
        var e = ProcessInfo.processInfo.environment
        e["SANE_CONFIG_DIR"] = r + "/etc/sane.d"
        e["LD_LIBRARY_PATH"] = r + "/lib/sane"
        return e
    }

    static var saneInstalled: Bool { FileManager.default.isExecutableFile(atPath: bin) }

    /// Schnelle Prüfung, ob der Scanner am USB hängt (ohne ihn anzusprechen).
    static func isConnected() -> Bool {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/sbin/ioreg")
        p.arguments = ["-p", "IOUSB", "-w0"]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return false }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        let text = String(decoding: data, as: UTF8.self)
        return text.contains("P-208II")
    }

    static func findDevice() throws -> String {
        guard saneInstalled else {
            throw ScanFailure.message(t("Der Scanner-Treiber fehlt. Bitte die App neu laden.", "The scanner driver is missing. Please download the app again."))
        }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: bin)
        if let e = environment { p.environment = e }
        p.arguments = ["-L"]
        let out = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        try p.run()
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        let text = String(decoding: data, as: UTF8.self)
        for line in text.split(separator: "\n") where line.contains("canon_dr") {
            if let a = line.firstIndex(of: "`"), let b = line[line.index(after: a)...].firstIndex(of: "'") {
                return String(line[line.index(after: a)..<b])
            }
        }
        throw ScanFailure.message(t("Scanner nicht gefunden. USB-Kabel prüfen und CaptureOnTouch beenden.", "Scanner not found. Check the USB cable and quit CaptureOnTouch."))
    }

    static func arguments(for s: ScanSettings, device: String, outDir: URL) -> [String] {
        func mm(_ v: Double) -> String { String(format: "%.1f", v) }
        var a = ["-d", device,
                 "--source", s.duplex ? "ADF Duplex" : "ADF Front",
                 "--mode", s.color == .color ? "Color" : "Gray",
                 "--resolution", String(s.dpi)]
        if let size = s.paper.size {
            // feste Seitengröße, das ganze Blatt bleibt erhalten
            a += ["--page-width", mm(min(size.w, 215.9)), "--page-height", mm(size.h),
                  "-x", mm(min(size.w, 215.8)), "-y", mm(size.h)]
        } else {
            a += ["--page-width", "215.9", "--page-height", "355.5", "-x", "215.8", "-y", "355.5"]
        }
        a += ["--format=png", "--batch=" + outDir.path + "/s%03d.png"]
        return a
    }

    /// Übersetzt Meldungen von SANE in verständliches Deutsch.
    static func friendlyError(_ stderr: String, scannedPages: Int) -> String? {
        let low = stderr.lowercased()
        if low.contains("out of documents") {
            return scannedPages == 0 ? t("Kein Papier im Einzug", "No paper in the feeder") : nil
        }
        if low.contains("jam") { return t("Papierstau. Blatt entfernen und neu einlegen.", "Paper jam. Remove the sheet and insert it again.") }
        if low.contains("double") { return t("Zwei Blätter gleichzeitig eingezogen", "Two sheets were fed at once") }
        if low.contains("cover") { return t("Die Abdeckung ist offen", "The cover is open") }
        if low.contains("busy") { return t("Ein anderes Programm benutzt den Scanner", "Another app is using the scanner") }
        if low.contains("invalid argument") && scannedPages == 0 { return t("Einstellungen abgelehnt. Andere Auflösung oder Farbe wählen.", "Settings rejected. Choose another resolution or color mode.") }
        let lines = stderr.split(separator: "\n").map(String.init).filter { !$0.hasPrefix("Scanning") && !$0.hasPrefix("Scanned") && !$0.isEmpty }
        if let last = lines.last { return t("Fehler am Scanner: \(last)", "Scanner error: \(last)") }
        return scannedPages == 0 ? t("Scan fehlgeschlagen", "Scan failed") : nil
    }
}

/// Ein laufender scanimage-Prozess.
final class ScanRun {
    private let process = Process()
    private let lock = NSLock()
    private var _stderr = ""
    private var _finished = false
    private var _status: Int32 = 0

    var stderrText: String { lock.lock(); defer { lock.unlock() }; return _stderr }
    var finished: Bool { lock.lock(); defer { lock.unlock() }; return _finished }
    var status: Int32 { lock.lock(); defer { lock.unlock() }; return _status }

    func start(arguments: [String]) throws {
        process.executableURL = URL(fileURLWithPath: ScannerCLI.bin)
        if let e = ScannerCLI.environment { process.environment = e }
        process.arguments = arguments
        let err = Pipe()
        process.standardError = err
        process.standardOutput = FileHandle.nullDevice
        err.fileHandleForReading.readabilityHandler = { [weak self] h in
            let d = h.availableData
            if d.isEmpty { h.readabilityHandler = nil; return }
            guard let self else { return }
            self.lock.lock()
            self._stderr += String(decoding: d, as: UTF8.self)
            self.lock.unlock()
        }
        process.terminationHandler = { [weak self] p in
            guard let self else { return }
            self.lock.lock()
            self._finished = true
            self._status = p.terminationStatus
            self.lock.unlock()
        }
        try process.run()
    }

    func cancel() {
        if process.isRunning { process.terminate() }
    }
}
