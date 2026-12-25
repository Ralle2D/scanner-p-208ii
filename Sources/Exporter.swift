import Foundation
import CoreGraphics
import CoreText
import ImageIO
import UniformTypeIdentifiers

enum Exporter {
    /// Schreibt die Seiten als PDF, JPG oder PNG. Gibt die erzeugten Dateien zurück.
    static func export(pages: [PageItem], settings s: ScanSettings, baseName: String, dir: URL,
                       progress: @escaping (Int, Int) -> Void) throws -> [URL] {
        guard !pages.isEmpty else { return [] }
        let fm = FileManager.default
        let ext = s.format.fileExtension

        // freien Namen suchen: "Name", dann "Name (2)" ...
        func names(for base: String) -> [String] {
            if s.format == .pdf || pages.count == 1 { return ["\(base).\(ext)"] }
            return (1...pages.count).map { "\(base) \($0).\(ext)" }
        }
        var base = baseName
        var n = 1
        while names(for: base).contains(where: { fm.fileExists(atPath: dir.appendingPathComponent($0).path) }) {
            n += 1
            base = "\(baseName) (\(n))"
        }
        let targets = names(for: base).map { dir.appendingPathComponent($0) }

        switch s.format {
        case .pdf:
            try writePDF(pages: pages, to: targets[0], ocr: s.ocr, progress: progress)
        case .jpg, .png:
            for (i, page) in pages.enumerated() {
                progress(i + 1, pages.count)
                guard let cg = Imaging.load(page.url) else {
                    throw ScanFailure.message(t("Seite \(i + 1) lässt sich nicht lesen", "Page \(i + 1) cannot be read"))
                }
                var rotated = Imaging.rotate(cg, turns: page.turns)
                if page.angle != 0 { rotated = Imaging.straighten(rotated, degrees: page.angle) }
                if let c = page.crop { rotated = Imaging.crop(rotated, normalized: c) }
                try Imaging.write(rotated, to: targets[i], type: s.format == .jpg ? .jpeg : .png,
                                  quality: s.format == .jpg ? 0.88 : nil, dpi: page.dpi)
            }
        }
        return targets
    }

    private static func writePDF(pages: [PageItem], to url: URL, ocr: Bool, progress: (Int, Int) -> Void) throws {
        let data = NSMutableData()
        guard let consumer = CGDataConsumer(data: data),
              let ctx = CGContext(consumer: consumer, mediaBox: nil, [
                kCGPDFContextCreator: "Scanner P-208II"
              ] as CFDictionary) else {
            throw ScanFailure.message(t("Das PDF lässt sich nicht anlegen", "The PDF cannot be created"))
        }
        for (i, page) in pages.enumerated() {
            progress(i + 1, pages.count)
            guard let loaded = Imaging.load(page.url) else {
                throw ScanFailure.message(t("Seite \(i + 1) lässt sich nicht lesen", "Page \(i + 1) cannot be read"))
            }
            var cg = Imaging.rotate(loaded, turns: page.turns)
            if page.angle != 0 { cg = Imaging.straighten(cg, degrees: page.angle) }
            if let c = page.crop { cg = Imaging.crop(cg, normalized: c) }
            // JPEG-Daten werden unverändert ins PDF übernommen, das hält die Datei klein
            var drawable = cg
            if let jpeg = Imaging.jpegData(cg, quality: 0.85),
               let src = CGImageSourceCreateWithData(jpeg as CFData, nil),
               let img = CGImageSourceCreateImageAtIndex(src, 0, nil) {
                drawable = img
            }
            var box = CGRect(x: 0, y: 0,
                             width: Double(cg.width) * 72.0 / Double(page.dpi),
                             height: Double(cg.height) * 72.0 / Double(page.dpi))
            ctx.beginPage(mediaBox: &box)
            ctx.draw(drawable, in: box)
            if ocr {
                drawInvisibleText(Imaging.recognize(cg), ctx: ctx, box: box)
            }
            ctx.endPage()
        }
        ctx.closePDF()
        do {
            try (data as Data).write(to: url, options: .atomic)
        } catch {
            throw ScanFailure.message(error.localizedDescription)
        }
    }

    private static func drawInvisibleText(_ lines: [TextLine], ctx: CGContext, box: CGRect) {
        ctx.saveGState()
        ctx.setTextDrawingMode(.invisible)
        for l in lines {
            let r = CGRect(x: l.box.minX * box.width, y: l.box.minY * box.height,
                           width: l.box.width * box.width, height: l.box.height * box.height)
            guard r.width > 1, r.height > 1 else { continue }
            let font = CTFontCreateWithName("Helvetica" as CFString, max(r.height * 0.8, 1), nil)
            let attr = NSAttributedString(string: l.text, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font])
            let line = CTLineCreateWithAttributedString(attr)
            let w = CTLineGetTypographicBounds(line, nil, nil, nil)
            guard w > 0 else { continue }
            ctx.textMatrix = CGAffineTransform(a: r.width / w, b: 0, c: 0, d: 1, tx: r.minX, ty: r.minY + r.height * 0.2)
            CTLineDraw(line, ctx)
        }
        ctx.restoreGState()
    }
}
