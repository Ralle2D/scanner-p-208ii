import SwiftUI
import AppKit

enum OutputFormat: String, CaseIterable, Identifiable, Codable {
    case pdf = "PDF", jpg = "JPG", png = "PNG"
    var id: String { rawValue }
    var fileExtension: String { rawValue.lowercased() }
}

enum ColorMode: String, CaseIterable, Identifiable, Codable {
    case color, gray, bw
    var id: String { rawValue }
    var title: String {
        switch self {
        case .color: return t("Farbe", "Color")
        case .gray: return t("Grau", "Gray")
        case .bw: return t("S/W", "B/W")
        }
    }
}

enum PaperSize: String, CaseIterable, Identifiable, Codable {
    case a4, a5, a6, letter, legal, auto
    /// US-Formate nur dort anbieten, wo sie üblich sein können
    static var offered: [PaperSize] { isGerman && !usPaper ? [.a4, .a5, .a6, .auto] : [.a4, .a5, .a6, .letter, .legal, .auto] }
    static var standard: PaperSize { usPaper ? .letter : .a4 }
    private static var usPaper: Bool { ["US", "CA", "MX", "PH"].contains(Locale.current.region?.identifier ?? "") }
    var id: String { rawValue }
    var title: String {
        switch self {
        case .a4: return "A4"
        case .a5: return "A5"
        case .a6: return "A6"
        case .letter: return "Letter"
        case .legal: return "Legal"
        case .auto: return t("Automatisch", "Automatic")
        }
    }
    /// Breite und Höhe in Millimetern (nil = automatisch)
    var size: (w: Double, h: Double)? {
        switch self {
        case .a4: return (210, 297)
        case .a5: return (148, 210)
        case .a6: return (105, 148)
        case .letter: return (215.9, 279.4)
        case .legal: return (215.9, 355.5)
        case .auto: return nil
        }
    }
}

let availableResolutions = [100, 150, 200, 240, 300, 400, 600]

struct ScanSettings: Codable, Equatable {
    var format: OutputFormat = .pdf
    var dpi: Int = 200
    var color: ColorMode = .color
    var duplex = true
    var skipBlank = true
    var straighten = false
    var autoRotate = true
    var cleanBackground = true
    var ocr = true
    var swapPairs = true
    var paper: PaperSize = .standard
}

struct Preset: Codable, Identifiable, Equatable {
    var name: String
    var settings: ScanSettings
    var builtin = false
    var id: String { name }

    static let builtins: [Preset] = [
        Preset(name: t("Dokument", "Document"), settings: ScanSettings(), builtin: true),
        Preset(name: t("Text schwarzweiß", "Black and white text"), settings: ScanSettings(format: .pdf, dpi: 300, color: .bw,
                                                               duplex: true, skipBlank: true, straighten: false,
                                                               autoRotate: true, cleanBackground: true, ocr: true,
                                                               swapPairs: true), builtin: true),
        Preset(name: t("Foto", "Photo"), settings: ScanSettings(format: .jpg, dpi: 600, color: .color,
                                                    duplex: false, skipBlank: false, straighten: false,
                                                    autoRotate: false, cleanBackground: false, ocr: false,
                                                    swapPairs: false), builtin: true)
    ]
}

struct PageItem: Identifiable {
    let id = UUID()
    var url: URL
    var dpi: Int
    var turns = 0
    var thumb: NSImage          // Anzeige (mit Zuschnitt)
    var thumbFull: NSImage      // Anzeige ohne Zuschnitt (gedreht und gerade gestellt)
    var thumbBase: NSImage      // nur um Vierteldrehungen gedreht
    var angle: Double = 0       // Feindrehung in Grad, positiv = gegen den Uhrzeigersinn
    var crop: CGRect? = nil     // normiert (0...1), Ursprung oben links, bezogen auf die gedrehte Seite
    var pixelSize: CGSize = .zero   // Größe des gescannten Bildes in Pixeln

    /// Seitengröße in Millimetern nach Drehung und Zuschnitt, z. B. "210 × 297 mm"
    var sizeText: String {
        guard pixelSize.width > 0, dpi > 0 else { return "" }
        var w = pixelSize.width, h = pixelSize.height
        if turns % 2 == 1 { swap(&w, &h) }
        if let c = crop { w *= c.width; h *= c.height }
        return String(format: "%.0f × %.0f mm", w / Double(dpi) * 25.4, h / Double(dpi) * 25.4)
    }
}

extension CGRect {
    /// Dreht ein normiertes Rechteck (Ursprung oben links) um eine Vierteldrehung. delta +1 = rechts, -1 = links.
    func rotatedQuarter(_ delta: Int) -> CGRect {
        if delta > 0 { return CGRect(x: 1 - (minY + height), y: minX, width: height, height: width) }
        return CGRect(x: minY, y: 1 - (minX + width), width: height, height: width)
    }
}

enum ScanFailure: LocalizedError {
    case message(String)
    var errorDescription: String? {
        switch self { case .message(let m): return m }
    }
}

struct AlertInfo: Identifiable {
    let id = UUID()
    var title: String
    var text: String
}

func defaultFileName() -> String {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.dateFormat = "yyyy-MM-dd"
    return "Scan " + f.string(from: Date())
}
