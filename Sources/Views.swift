import SwiftUI
import AppKit

struct ContentView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        HStack(spacing: 0) {
            SettingsPanel()
                .frame(width: 330)
            Divider()
            VStack(spacing: 0) {
                PageArea()
                Divider()
                BottomBar()
            }
        }
        .frame(minWidth: 940, minHeight: 620)
        .alert(item: $model.alertInfo) { info in
            Alert(title: Text(info.title), message: Text(info.text), dismissButton: .default(Text("OK")))
        }
        .sheet(item: Binding(get: { model.previewID.map { IDBox(id: $0) } }, set: { model.previewID = $0?.id })) { box in
            PreviewSheet(pageID: box.id)
        }
    }
}

struct IDBox: Identifiable { let id: UUID }

final class Flag: ObservableObject { @Published var on = false }
final class ImageBox: ObservableObject { @Published var image: NSImage? }

// MARK: Einstellungen

struct SettingsPanel: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                card {
                    ScannerStatus()
                    PresetMenu()
                }
                card(t("Ausgabe", "Output")) {
                    row(t("Format", "Format")) {
                        Picker("", selection: $model.settings.format) {
                            ForEach(OutputFormat.allCases) { Text($0.rawValue).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 170)
                    }
                    .help(t("PDF: alle Seiten in einer Datei\nJPG: ein Bild pro Seite, klein\nPNG: ein Bild pro Seite, verlustfrei", "PDF: all pages in one file\nJPG: one image per page, small\nPNG: one image per page, lossless"))
                    row(t("Auflösung", "Resolution")) {
                        Picker("", selection: $model.settings.dpi) {
                            ForEach(availableResolutions, id: \.self) { d in
                                Text(d == 200 ? t("200 dpi (Standard)", "200 dpi (default)") : "\(d) dpi").tag(d)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 170)
                    }
                    .help(t("Für Dokumente reichen 200 dpi", "200 dpi is enough for documents"))
                    row(t("Farbe", "Color")) {
                        Picker("", selection: $model.settings.color) {
                            ForEach(ColorMode.allCases) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 170)
                    }
                    .help(t("Grau und S/W ergeben kleinere Dateien. Bei S/W können blasse Stellen fehlen.", "Gray and B/W make smaller files. B/W may drop faint areas."))
                    row(t("Papierformat", "Paper size")) {
                        Picker("", selection: $model.settings.paper) {
                            ForEach(PaperSize.offered) { Text($0.title).tag($0) }
                        }
                        .labelsHidden()
                        .frame(width: 170)
                    }
                    .help(t("„Automatisch“ erkennt die Papierkante, etwa bei Belegen", "“Automatic” detects the paper edges, for example for receipts"))
                    Text(model.settings.paper == .auto
                         ? t("Papierkante wird erkannt", "Detects the paper edges")
                         : t("Für Belege „Automatisch“ wählen", "Choose “Automatic” for receipts"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                card(t("Seiten", "Pages")) {
                    check(t("Beidseitig scannen", "Scan both sides"), $model.settings.duplex)
                        .help(t("Vorder- und Rückseite in einem Durchgang", "Front and back in one pass"))
                    check(t("Leere Seiten verwerfen", "Discard blank pages"), $model.settings.skipBlank)
                        .help(t("Zum Beispiel leere Rückseiten", "For example blank backs"))
                    check(t("Schräge Seiten geraderichten", "Straighten tilted pages"), $model.settings.straighten)
                        .help(t("Bis 5°. Von Hand: „Ausrichten“ in der Vorschau.", "Up to 5°. Manually: “Straighten” in the preview."))
                    check(t("Nach Leserichtung drehen", "Rotate to reading direction"), $model.settings.autoRotate)
                        .help(t("Braucht genug Text auf der Seite", "Needs enough text on the page"))
                    check(t("Farbstich entfernen, Papier aufhellen", "Remove color cast, whiten paper"), $model.settings.cleanBackground)
                        .help(t("Blendet auch durchscheinende Schrift der Rückseite aus", "Also hides text showing through from the back"))
                    if model.settings.format == .pdf {
                        check(t("Text durchsuchbar machen (OCR)", "Make text searchable (OCR)"), $model.settings.ocr)
                            .help(t("Legt den erkannten Text unsichtbar ins PDF", "Adds the recognized text invisibly to the PDF"))
                    }
                    row(t("Einlegen mit", "Insert with")) {
                        Picker("", selection: $model.settings.swapPairs) {
                            Text(t("Vorderseite zu mir", "Front facing me")).tag(true)
                            Text(t("Rückseite zu mir", "Back facing me")).tag(false)
                        }
                        .labelsHidden()
                        .frame(width: 150)
                    }
                    .help(t("Bestimmt die Reihenfolge der Seiten", "Sets the page order"))
                }
                card(t("Speichern", "Save")) {
                    row(t("Name", "Name")) {
                        TextField(t("Dateiname", "File name"), text: $model.fileName)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 190)
                    }
                    row(t("Ordner", "Folder")) {
                        HStack(spacing: 6) {
                            Text(model.saveDirectory.lastPathComponent)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .foregroundStyle(.secondary)
                            Button(t("Ändern …", "Change…")) { model.chooseFolder() }
                        }
                    }
                }
            }
            .padding(14)
        }
        .background(.regularMaterial)
    }

    private func card<Content: View>(_ title: String? = nil, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
            }
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.55), in: RoundedRectangle(cornerRadius: 10))
    }

    private func row<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        HStack {
            Text(title).font(.callout)
            Spacer(minLength: 6)
            content()
        }
    }

    private func check(_ title: String, _ binding: Binding<Bool>) -> some View {
        Toggle(title, isOn: binding)
            .toggleStyle(.checkbox)
            .font(.callout)
    }
}

struct ScannerStatus: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "scanner")
                .font(.title3)
                .foregroundStyle(model.scannerConnected ? Color.accentColor : .secondary)
            Text("Canon P-208II").font(.headline).lineLimit(1)
            Spacer()
            Circle()
                .fill(model.scannerConnected ? Color.green : Color.orange)
                .frame(width: 8, height: 8)
            Text(model.scannerConnected ? t("Verbunden", "Connected") : t("Nicht gefunden", "Not found"))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

struct PresetMenu: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        Menu {
            ForEach(Preset.builtins) { p in
                Button(p.name) { model.apply(p) }
            }
            if !model.customPresets.isEmpty {
                Divider()
                ForEach(model.customPresets) { p in
                    Button(p.name) { model.apply(p) }
                }
            }
            Divider()
            Button(t("Einstellungen sichern …", "Save Settings…")) { askForPresetName() }
            if !model.customPresets.isEmpty {
                Menu(t("Eigene löschen", "Delete Custom")) {
                    ForEach(model.customPresets) { p in
                        Button(p.name, role: .destructive) { model.deletePreset(p) }
                    }
                }
            }
        } label: {
            HStack {
                Image(systemName: "slider.horizontal.3")
                Text(model.currentPresetName ?? t("Eigene Einstellungen", "Custom settings"))
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func askForPresetName() {
        let alert = NSAlert()
        alert.messageText = t("Einstellungen sichern", "Save settings")
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        field.placeholderString = t("z. B. Rechnungen", "e.g. Invoices")
        alert.accessoryView = field
        alert.addButton(withTitle: t("Sichern", "Save"))
        alert.addButton(withTitle: t("Abbrechen", "Cancel"))
        alert.window.initialFirstResponder = field
        if alert.runModal() == .alertFirstButtonReturn {
            model.saveCurrentAsPreset(named: field.stringValue)
        }
    }
}

// MARK: Seitenbereich

struct PageArea: View {
    @EnvironmentObject var model: AppModel
    private let columns = [GridItem(.adaptive(minimum: 190, maximum: 260), spacing: 20)]

    var body: some View {
        ZStack {
            Color(nsColor: .underPageBackgroundColor)
            if model.pages.isEmpty {
                EmptyState()
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 24) {
                        ForEach(Array(model.pages.enumerated()), id: \.element.id) { index, page in
                            PageCard(page: page, number: index + 1)
                        }
                    }
                    .padding(24)
                }
            }
            if model.isScanning && model.pages.isEmpty {
                // Fortschritt über dem leeren Zustand
                VStack { Spacer() }
            }
        }
    }
}

struct EmptyState: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: model.isScanning ? "doc.text.viewfinder" : "doc.viewfinder")
                .font(.system(size: 64, weight: .light))
                .foregroundStyle(.tertiary)
                .symbolEffect(.pulse, isActive: model.isScanning)
            Text(model.isScanning ? t("Scanne …", "Scanning…") : t("Bereit", "Ready"))
                .font(.title2.weight(.semibold))
            Text(model.isScanning ? model.statusText : t("Papier einlegen und auf „Scannen“ klicken", "Insert paper and click “Scan”"))
                .foregroundStyle(.secondary)
            if let n = model.notice {
                Label(n, systemImage: "info.circle")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(.top, 4)
            }
        }
        .multilineTextAlignment(.center)
        .padding()
    }
}

struct PageCard: View {
    @EnvironmentObject var model: AppModel
    let page: PageItem
    let number: Int
    @StateObject private var hoverFlag = Flag()

    var body: some View {
        VStack(spacing: 10) {
            Image(nsImage: page.thumb)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .shadow(color: .black.opacity(0.18), radius: 6, y: 3)
                .overlay(alignment: .bottom) {
                    if hoverFlag.on {
                        HStack(spacing: 14) {
                            iconButton("rotate.left", help: t("Nach links drehen", "Rotate left")) { model.rotate(page.id, by: -1) }
                            iconButton("rotate.right", help: t("Nach rechts drehen", "Rotate right")) { model.rotate(page.id, by: 1) }
                            iconButton("trash", help: t("Seite löschen", "Delete page")) { model.delete(page.id) }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(.regularMaterial, in: Capsule())
                        .padding(.bottom, 10)
                        .transition(.opacity)
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 230)
            Text(t("Seite \(number)", "Page \(number)") + (page.sizeText.isEmpty ? "" : " · " + page.sizeText))
                .font(.callout.weight(.medium))
                .foregroundStyle(.secondary)
        }
        .onHover { h in withAnimation(.easeOut(duration: 0.12)) { hoverFlag.on = h } }
        .onTapGesture(count: 2) { model.previewID = page.id }
        .draggable(page.id.uuidString)
        .dropDestination(for: String.self) { items, _ in
            model.move(items.first, before: page.id)
            return true
        }
    }

    private func iconButton(_ name: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name).font(.system(size: 15, weight: .medium))
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

// MARK: Untere Leiste

struct BottomBar: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        HStack(spacing: 12) {
            Button(t("Beenden", "Quit")) { NSApp.terminate(nil) }
                .controlSize(.large)

            if !model.pages.isEmpty {
                Button(role: .destructive) { model.discardAll() } label: {
                    Label(t("Verwerfen", "Discard"), systemImage: "trash")
                }
                .controlSize(.large)
                .disabled(model.isScanning || model.isSaving)
            }

            if model.isScanning || model.isSaving {
                ProgressView().controlSize(.small)
                Text(model.statusText)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            } else if !model.pages.isEmpty {
                Text(summary)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if model.isScanning {
                Button(t("Abbrechen", "Cancel")) { model.cancelScan() }
                    .controlSize(.large)
            } else if model.pages.isEmpty {
                Button { model.startScan() } label: {
                    Label(t("Scannen", "Scan"), systemImage: "scanner")
                        .frame(minWidth: 120)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(model.isSaving)
            } else {
                Button { model.startScan() } label: {
                    Label(t("Weitere Seiten scannen", "Scan More Pages"), systemImage: "plus.circle")
                }
                .controlSize(.large)
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(model.isSaving)

                Button { model.save() } label: {
                    Label(t("Speichern", "Save"), systemImage: "square.and.arrow.down")
                        .frame(minWidth: 100)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .keyboardShortcut("s", modifiers: .command)
                .disabled(model.isSaving)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .background(.bar)
    }

    private var summary: String {
        let n = model.pages.count
        var text = pageCount(n)
        if let notice = model.notice { text += " · " + notice }
        return text
    }
}

// MARK: Große Vorschau mit Zuschnittrahmen

final class CropModel: ObservableObject {
    @Published var rect = CGRect(x: 0, y: 0, width: 1, height: 1)
    var start: CGRect?
    var isFull: Bool { rect.minX < 0.003 && rect.minY < 0.003 && rect.width > 0.994 && rect.height > 0.994 }
}

enum CropHandle: CaseIterable {
    case nw, n, ne, e, se, s, sw, w
    var left: Bool { self == .nw || self == .w || self == .sw }
    var right: Bool { self == .ne || self == .e || self == .se }
    var top: Bool { self == .nw || self == .n || self == .ne }
    var bottom: Bool { self == .sw || self == .s || self == .se }
    var isCorner: Bool { self == .nw || self == .ne || self == .se || self == .sw }
}

struct CropOverlay: View {
    @ObservedObject var crop: CropModel
    let imageSize: CGSize
    let onCommit: (CGRect) -> Void

    var body: some View {
        GeometryReader { geo in
            let scale = min(geo.size.width / imageSize.width, geo.size.height / imageSize.height)
            let dw = imageSize.width * scale
            let dh = imageSize.height * scale
            let ox = (geo.size.width - dw) / 2
            let oy = (geo.size.height - dh) / 2
            let r = crop.rect
            let frame = CGRect(x: ox + r.minX * dw, y: oy + r.minY * dh, width: r.width * dw, height: r.height * dh)
            ZStack(alignment: .topLeading) {
                Path { p in
                    p.addRect(CGRect(x: ox, y: oy, width: dw, height: dh))
                    p.addRect(frame)
                }
                .fill(Color.black.opacity(0.45), style: FillStyle(eoFill: true))
                .allowsHitTesting(false)

                Rectangle()
                    .stroke(Color.accentColor, lineWidth: 2)
                    .frame(width: frame.width, height: frame.height)
                    .offset(x: frame.minX, y: frame.minY)
                    .allowsHitTesting(false)

                Color.clear
                    .contentShape(Rectangle())
                    .frame(width: frame.width, height: frame.height)
                    .offset(x: frame.minX, y: frame.minY)
                    .gesture(drag(nil, dw: dw, dh: dh))

                ForEach(CropHandle.allCases, id: \.self) { h in
                    let cx = h.left ? frame.minX : (h.right ? frame.maxX : frame.midX)
                    let cy = h.top ? frame.minY : (h.bottom ? frame.maxY : frame.midY)
                    Circle()
                        .fill(Color.white)
                        .overlay(Circle().stroke(Color.accentColor, lineWidth: 2))
                        .frame(width: h.isCorner ? 14 : 11, height: h.isCorner ? 14 : 11)
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                        .offset(x: cx - 14, y: cy - 14)
                        .gesture(drag(h, dw: dw, dh: dh))
                }
            }
        }
    }

    private func drag(_ handle: CropHandle?, dw: CGFloat, dh: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 1)
            .onChanged { v in
                if crop.start == nil { crop.start = crop.rect }
                guard let s = crop.start else { return }
                let dx = v.translation.width / dw
                let dy = v.translation.height / dh
                let minSize: CGFloat = 0.05
                var minX = s.minX, maxX = s.maxX, minY = s.minY, maxY = s.maxY
                if let h = handle {
                    if h.left { minX = min(max(s.minX + dx, 0), maxX - minSize) }
                    if h.right { maxX = max(min(s.maxX + dx, 1), minX + minSize) }
                    if h.top { minY = min(max(s.minY + dy, 0), maxY - minSize) }
                    if h.bottom { maxY = max(min(s.maxY + dy, 1), minY + minSize) }
                } else {
                    let nx = min(max(s.minX + dx, 0), 1 - s.width)
                    let ny = min(max(s.minY + dy, 0), 1 - s.height)
                    minX = nx; maxX = nx + s.width
                    minY = ny; maxY = ny + s.height
                }
                crop.rect = CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
            }
            .onEnded { _ in
                crop.start = nil
                onCommit(crop.rect)
            }
    }
}

final class ToolModel: ObservableObject {
    @Published var straighten = false
}

final class LineModel: ObservableObject {
    @Published var a: CGPoint?
    @Published var b: CGPoint?
}

/// Linealwerkzeug wie in Photoshop: Linie entlang einer Kante oder Textzeile ziehen.
struct LineOverlay: View {
    @ObservedObject var line: LineModel
    let onFinish: (Double) -> Void   // Winkel der Linie zur nächsten Waagerechten/Senkrechten, Grad, positiv = aufwärts nach rechts

    var body: some View {
        ZStack {
            Color.clear
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 4)
                        .onChanged { v in
                            line.a = v.startLocation
                            line.b = v.location
                        }
                        .onEnded { v in
                            let dx = v.location.x - v.startLocation.x
                            let dy = v.location.y - v.startLocation.y
                            line.a = nil
                            line.b = nil
                            guard hypot(dx, dy) >= 40 else { return }
                            var t = atan2(-dy, dx) * 180 / Double.pi
                            while t > 45 { t -= 90 }
                            while t <= -45 { t += 90 }
                            onFinish(t)
                        }
                )
            if let a = line.a, let b = line.b {
                Path { p in
                    p.move(to: a)
                    p.addLine(to: b)
                }
                .stroke(Color.black, style: StrokeStyle(lineWidth: 3, lineCap: .butt))
                .allowsHitTesting(false)
                Path { p in
                    p.move(to: a)
                    p.addLine(to: b)
                }
                .stroke(Color(red: 0.0, green: 0.92, blue: 1.0), style: StrokeStyle(lineWidth: 2, lineCap: .butt))
                .allowsHitTesting(false)
                ForEach([a, b], id: \.x) { pt in
                    Circle()
                        .fill(Color(red: 1.0, green: 0.0, blue: 0.8))
                        .overlay(Circle().stroke(Color.black, lineWidth: 2))
                        .frame(width: 7, height: 7)
                        .position(pt)
                        .allowsHitTesting(false)
                }
            }
        }
    }
}

struct PreviewSheet: View {
    @EnvironmentObject var model: AppModel
    let pageID: UUID
    @StateObject private var box = ImageBox()
    @StateObject private var crop = CropModel()
    @StateObject private var tool = ToolModel()
    @StateObject private var line = LineModel()

    /// Fenstergröße: höchstens zwei Drittel des sichtbaren Bildschirms, damit unten Platz zum Dock bleibt.
    static var size: CGSize {
        let visible = NSScreen.main?.visibleFrame.size ?? CGSize(width: 1400, height: 900)
        let h = min(740, visible.height * 0.70)
        let w = max(680, min(h * 0.9, visible.width * 0.8))
        return CGSize(width: w, height: h)
    }

    private var angle: Double { model.pages.first(where: { $0.id == pageID })?.angle ?? 0 }

    private var hintText: String {
        if tool.straighten {
            return t("Linie entlang einer Papierkante oder Textzeile ziehen", "Draw a line along a paper edge or line of text")
        }
        if !crop.isFull, let size = model.pages.first(where: { $0.id == pageID })?.sizeText, !size.isEmpty {
            return t("Zuschnitt: \(size)", "Crop: \(size)")
        }
        return t("Zuschneiden: Rahmen an Kanten oder Ecken ziehen", "Crop: drag the edges or corners of the frame")
    }

    var body: some View {
        VStack(spacing: 0) {
            Group {
                if let image = box.image {
                    Image(nsImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .overlay {
                            if tool.straighten {
                                LineOverlay(line: line) { t in applyStraighten(t) }
                            } else {
                                CropOverlay(crop: crop, imageSize: image.size) { model.setCrop(pageID, $0) }
                            }
                        }
                } else {
                    ProgressView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(16)
            .contentShape(Rectangle())
            .onTapGesture(count: 2) { if !tool.straighten { model.previewID = nil } }
            Divider()
            VStack(alignment: .leading, spacing: 10) {
                Text(hintText)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button {
                        tool.straighten.toggle()
                    } label: {
                        Label(t("Ausrichten", "Straighten"), systemImage: "ruler")
                    }
                    .buttonStyle(.bordered)
                    .tint(tool.straighten ? .accentColor : nil)
                    .controlSize(.large)
                    HStack(spacing: 4) {
                        Button { rotatePage(-1) } label: { Image(systemName: "rotate.left") }
                            .help(t("90° nach links", "90° left"))
                        Button { rotatePage(1) } label: { Image(systemName: "rotate.right") }
                            .help(t("90° nach rechts", "90° right"))
                        Button { rotatePage(2) } label: { Text("180°").fixedSize() }
                    }
                    .controlSize(.large)
                    if angle != 0 {
                        Text(String(format: "%.1f°", locale: .current, abs(angle)))
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        Button(t("Nicht drehen", "Reset Rotation")) {
                            model.setAngle(pageID, 0)
                            crop.rect = CGRect(x: 0, y: 0, width: 1, height: 1)
                            Task { await loadImage() }
                        }
                        .controlSize(.large)
                    }
                    Spacer()
                    Button(t("Ganze Seite", "Reset Crop")) {
                        crop.rect = CGRect(x: 0, y: 0, width: 1, height: 1)
                        model.setCrop(pageID, crop.rect)
                    }
                    .controlSize(.large)
                    .disabled(crop.isFull)
                    if crop.isFull {
                        Button(t("Schließen", "Close")) { model.previewID = nil }
                            .keyboardShortcut(.defaultAction)
                            .controlSize(.large)
                    } else {
                        Button(t("Zuschneiden", "Apply Crop")) { model.previewID = nil }
                            .buttonStyle(.borderedProminent)
                            .keyboardShortcut(.defaultAction)
                            .controlSize(.large)
                    }
                }
            }
            .padding(12)
        }
        .onExitCommand { model.previewID = nil }
        .frame(width: PreviewSheet.size.width, height: PreviewSheet.size.height)
        .task {
            if let page = model.pages.first(where: { $0.id == pageID }) {
                crop.rect = page.crop ?? CGRect(x: 0, y: 0, width: 1, height: 1)
            }
            await loadImage()
        }
    }

    private func rotatePage(_ quarters: Int) {
        if quarters == 2 {
            model.rotate(pageID, by: 1)
            model.rotate(pageID, by: 1)
        } else {
            model.rotate(pageID, by: quarters)
        }
        if let page = model.pages.first(where: { $0.id == pageID }) {
            crop.rect = page.crop ?? CGRect(x: 0, y: 0, width: 1, height: 1)
        }
        Task { await loadImage() }
    }

    private func applyStraighten(_ t: Double) {
        model.setAngle(pageID, angle - t)
        crop.rect = CGRect(x: 0, y: 0, width: 1, height: 1)
        tool.straighten = false
        Task { await loadImage() }
    }

    private func loadImage() async {
        guard let page = model.pages.first(where: { $0.id == pageID }) else { return }
        let url = page.url, turns = page.turns, angle = page.angle
        box.image = await Task.detached { () -> NSImage? in
            guard let cg = Imaging.load(url) else { return nil }
            var r = Imaging.rotate(cg, turns: turns)
            if angle != 0 { r = Imaging.straighten(r, degrees: angle) }
            return Imaging.thumbnail(r, maxSide: 1800)
        }.value
    }
}
