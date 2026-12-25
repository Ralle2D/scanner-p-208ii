import Foundation
import CoreImage
import ImageIO
import Vision
import AppKit
import UniformTypeIdentifiers

struct TextLine {
    var text: String
    var box: CGRect   // normiert, Ursprung unten links
}

enum Imaging {
    static let ciContext = CIContext()
    static let srgb = CGColorSpace(name: CGColorSpace.sRGB)!

    // MARK: Laden, Schreiben

    static func load(_ url: URL) -> CGImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(src, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
    }

    static func write(_ cg: CGImage, to url: URL, type: UTType, quality: Double? = nil, dpi: Int? = nil) throws {
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil) else {
            throw ScanFailure.message(t("„\(url.lastPathComponent)“ lässt sich nicht anlegen", "“\(url.lastPathComponent)” cannot be created"))
        }
        var props: [CFString: Any] = [:]
        if let quality { props[kCGImageDestinationLossyCompressionQuality] = quality }
        if let dpi {
            props[kCGImagePropertyDPIWidth] = dpi
            props[kCGImagePropertyDPIHeight] = dpi
        }
        CGImageDestinationAddImage(dest, cg, props as CFDictionary)
        guard CGImageDestinationFinalize(dest) else {
            throw ScanFailure.message(t("„\(url.lastPathComponent)“ lässt sich nicht schreiben", "“\(url.lastPathComponent)” cannot be written"))
        }
    }

    static func jpegData(_ cg: CGImage, quality: Double) -> Data? {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, cg, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return data as Data
    }

    /// Bild ohne Alphakanal (für JPEG und PDF).
    static func opaque(_ cg: CGImage) -> CGImage? {
        guard let c = CGContext(data: nil, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: 0,
                                space: srgb, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        c.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        c.fill(CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        c.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        return c.makeImage()
    }

    static func render(_ ci: CIImage) -> CGImage? {
        guard let cg = ciContext.createCGImage(ci, from: ci.extent, format: .RGBA8, colorSpace: srgb) else { return nil }
        return opaque(cg)
    }

    // MARK: Drehen, Vorschau

    static func apply(_ o: CGImagePropertyOrientation, to cg: CGImage) -> CGImage {
        render(CIImage(cgImage: cg).oriented(o)) ?? cg
    }

    static func rotate(_ cg: CGImage, turns: Int) -> CGImage {
        switch ((turns % 4) + 4) % 4 {
        case 1: return apply(.right, to: cg)
        case 2: return apply(.down, to: cg)
        case 3: return apply(.left, to: cg)
        default: return cg
        }
    }

    /// Dreht das Bild um einen beliebigen Winkel (Grad, positiv = gegen den Uhrzeigersinn).
    /// Größe bleibt gleich, die Ecken werden weiß.
    static func straighten(_ cg: CGImage, degrees: Double) -> CGImage {
        if abs(degrees) < 0.005 { return cg }
        let ci = CIImage(cgImage: cg)
        let ext = ci.extent
        let cx = ext.midX, cy = ext.midY
        var t = CGAffineTransform(translationX: cx, y: cy)
        t = t.rotated(by: CGFloat(degrees * Double.pi / 180))
        t = t.translatedBy(x: -cx, y: -cy)
        let white = CIImage(color: CIColor(red: 1, green: 1, blue: 1)).cropped(to: ext)
        let rotated = ci.transformed(by: t, highQualityDownsample: true).composited(over: white).cropped(to: ext)
        return render(rotated) ?? cg
    }

    /// Schätzt die Schräglage einer Textseite in Grad (Zeilenprofil-Methode). Ergebnis: Winkel, um den
    /// gedreht werden muss (positiv = gegen den Uhrzeigersinn). 0, wenn nichts Sicheres gefunden wird.
    static func detectSkew(_ cg: CGImage) -> Double {
        let scale = min(1.0, 900.0 / Double(max(cg.width, cg.height)))
        let w = max(1, Int(Double(cg.width) * scale)), h = max(1, Int(Double(cg.height) * scale))
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                  space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue),
              let data = ctx.data else { return 0 }
        ctx.interpolationQuality = .high
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        let px = data.bindMemory(to: UInt8.self, capacity: w * h)
        // dunkle Pixel einsammeln (Rand ausgelassen)
        let mx = Int(Double(w) * 0.04), my = Int(Double(h) * 0.04)
        var xs = [Float](), ys = [Float]()
        for y in stride(from: my, to: h - my, by: 1) {
            for x in stride(from: mx, to: w - mx, by: 1) where px[y * w + x] < 110 {
                xs.append(Float(x - w / 2)); ys.append(Float(y - h / 2))
            }
        }
        if xs.count < 400 { return 0 }
        let bins = h * 2
        func score(_ deg: Double) -> Double {
            let r = deg * Double.pi / 180
            let c = Float(cos(r)), sn = Float(sin(r))
            var hist = [Float](repeating: 0, count: bins)
            for i in 0..<xs.count {
                let yy = -xs[i] * sn + ys[i] * c + Float(h)
                let b = Int(yy)
                if b >= 0 && b < bins { hist[b] += 1 }
            }
            var sum: Double = 0
            for v in hist { sum += Double(v) * Double(v) }
            return sum
        }
        var best = 0.0, bestScore = -1.0
        var a = -5.0
        while a <= 5.0 { let sc = score(a); if sc > bestScore { bestScore = sc; best = a }; a += 0.25 }
        var fine = best - 0.25, fineBest = best, fineScore = -1.0
        while fine <= best + 0.25 { let sc = score(fine); if sc > fineScore { fineScore = sc; fineBest = fine }; fine += 0.05 }
        // nur drehen, wenn es sich wirklich lohnt
        let base = score(0)
        if abs(fineBest) < 0.15 || fineScore < base * 1.03 { return 0 }
        return fineBest
    }

    /// Wie `straighten`, aber die Fläche wird so vergrößert, dass nichts abgeschnitten wird (Ränder weiß).
    static func straightenExpanding(_ cg: CGImage, degrees: Double) -> CGImage {
        if abs(degrees) < 0.005 { return cg }
        let ci = CIImage(cgImage: cg)
        let ext = ci.extent
        let r = degrees * Double.pi / 180
        let nw = (Double(ext.width) * abs(cos(r)) + Double(ext.height) * abs(sin(r))).rounded(.up)
        let nh = (Double(ext.width) * abs(sin(r)) + Double(ext.height) * abs(cos(r))).rounded(.up)
        var t = CGAffineTransform(translationX: nw / 2, y: nh / 2)
        t = t.rotated(by: CGFloat(r))
        t = t.translatedBy(x: -ext.midX, y: -ext.midY)
        let newExt = CGRect(x: 0, y: 0, width: nw, height: nh)
        let white = CIImage(color: CIColor(red: 1, green: 1, blue: 1)).cropped(to: newExt)
        let rotated = ci.transformed(by: t, highQualityDownsample: true).composited(over: white).cropped(to: newExt)
        return render(rotated) ?? cg
    }

    /// Schneidet ein normiertes Rechteck (Ursprung oben links) aus.
    static func crop(_ cg: CGImage, normalized r: CGRect) -> CGImage {
        let x = Int((r.minX * Double(cg.width)).rounded())
        let y = Int((r.minY * Double(cg.height)).rounded())
        let w = max(1, min(cg.width - x, Int((r.width * Double(cg.width)).rounded())))
        let h = max(1, min(cg.height - y, Int((r.height * Double(cg.height)).rounded())))
        return cg.cropping(to: CGRect(x: x, y: y, width: w, height: h)) ?? cg
    }

    static func thumbnail(_ cg: CGImage, maxSide: Int) -> NSImage {
        let scale = min(1.0, Double(maxSide) / Double(max(cg.width, cg.height)))
        let w = max(1, Int(Double(cg.width) * scale)), h = max(1, Int(Double(cg.height) * scale))
        guard let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                space: srgb, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else {
            return NSImage(cgImage: cg, size: NSSize(width: w, height: h))
        }
        c.interpolationQuality = .high
        c.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        let out = c.makeImage() ?? cg
        return NSImage(cgImage: out, size: NSSize(width: w, height: h))
    }

    // MARK: Aufbereiten (Farbstich, Papier aufhellen, Schwarzweiß)

    /// Gleicht den Papierhintergrund aus: schätzt die Papierfarbe über eine grobe Hintergrundkarte
    /// und teilt das Bild durch diese Karte. Weißes Papier wird gleichmäßig weiß, Streifen verschwinden.
    static func clean(_ cg: CGImage, threshold: Bool) -> CGImage {
        let ci = CIImage(cgImage: cg)
        let ext = ci.extent
        let factor: CGFloat = 1.0 / 8.0
        let small = ci.applyingFilter("CILanczosScaleTransform",
                                      parameters: [kCIInputScaleKey: factor, kCIInputAspectRatioKey: 1.0])
        let smallExt = small.extent
        let maxed = small.clampedToExtent()
            .applyingFilter("CIMorphologyMaximum", parameters: [kCIInputRadiusKey: 3.0])
            .cropped(to: smallExt)
        let blurred = maxed.clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 3.0])
            .cropped(to: smallExt)
        let background = blurred
            .transformed(by: CGAffineTransform(scaleX: ext.width / smallExt.width, y: ext.height / smallExt.height))
            .cropped(to: ext)
        var out = background.applyingFilter("CIDivideBlendMode", parameters: [kCIInputBackgroundImageKey: ci])
        // etwas aufhellen, damit durchscheinende Rückseiten im Weiß verschwinden
        out = out.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: 1.1, y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 0, y: 1.1, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: 1.1, w: 0)
        ])
        if threshold {
            out = out.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0.0])
            out = out.applyingFilter("CIColorThreshold", parameters: ["inputThreshold": 0.72])
        }
        guard let result = render(out.cropped(to: ext)) else { return cg }
        return whitenEdges(result, width: max(4, cg.width / 400))
    }

    /// Findet das Papier auf dem hellgrauen Scannerhintergrund. Liefert das Rechteck in Pixeln
    /// (Ursprung oben links) oder nil, wenn kein Hintergrund erkennbar ist (Blatt füllt alles).
    static func detectPaper(_ cg: CGImage) -> CGRect? {
        let sc = 0.25
        let w = max(16, Int(Double(cg.width) * sc)), h = max(16, Int(Double(cg.height) * sc))
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: srgb, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue),
              let data = ctx.data else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        let px = data.bindMemory(to: UInt8.self, capacity: w * h * 4)

        // Hintergrundfarbe: Median aus den vier Ecken (je 4 %)
        let cw = max(2, w / 25), ch = max(2, h / 25)
        var rs: [Int] = [], gs: [Int] = [], bs: [Int] = []
        for (x0, y0) in [(0, 0), (w - cw, 0), (0, h - ch), (w - cw, h - ch)] {
            for y in y0..<(y0 + ch) { for x in x0..<(x0 + cw) {
                let o = (y * w + x) * 4
                rs.append(Int(px[o])); gs.append(Int(px[o + 1])); bs.append(Int(px[o + 2]))
            } }
        }
        func med(_ a: [Int]) -> Int { a.sorted()[a.count / 2] }
        let br = med(rs), bg = med(gs), bb = med(bs)
        // Der Hintergrund muss gleichmäßig sein, sonst sind die Ecken Papier (Blatt füllt die Fläche)
        let spread = (rs.max()! - rs.min()!) + (gs.max()! - gs.min()!) + (bs.max()! - bs.min()!)
        if spread > 60 { return nil }

        var rowCount = [Int](repeating: 0, count: h)
        var colCount = [Int](repeating: 0, count: w)
        for y in 0..<h { for x in 0..<w {
            let o = (y * w + x) * 4
            let d = max(abs(Int(px[o]) - br), abs(Int(px[o + 1]) - bg), abs(Int(px[o + 2]) - bb))
            if d > 7 { rowCount[y] += 1; colCount[x] += 1 }
        } }
        func span(_ counts: [Int], minCount: Int, run: Int) -> (Int, Int)? {
            var first = -1, last = -1, streak = 0
            for i in 0..<counts.count {
                if counts[i] >= minCount { streak += 1; if streak >= run { if first < 0 { first = i - run + 1 }; last = i } } else { streak = 0 }
            }
            return first >= 0 ? (first, last) : nil
        }
        guard let (y0, y1) = span(rowCount, minCount: max(3, w / 25), run: 4),
              let (x0, x1) = span(colCount, minCount: max(3, h / 25), run: 4) else { return nil }
        // zurück auf volle Auflösung, 1 mm nach innen (Schatten, Papierkante)
        let f = 1.0 / sc
        let inset = Double(cg.width) / 2338.0 * 8.0
        var r = CGRect(x: Double(x0) * f + inset, y: Double(y0) * f + inset,
                       width: Double(x1 - x0 + 1) * f - 2 * inset, height: Double(y1 - y0 + 1) * f - 2 * inset)
        r = r.intersection(CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        guard r.width > 100, r.height > 100 else { return nil }
        return r.integral
    }

    /// Entfernt dünne dunkle Linien am Seitenrand (Papierkante, Einzugsschatten), auch schräge
    /// und teilweise blasse. Gesucht wird ein dünner, glatter dunkler Strich direkt am Rand.
    /// Text, Logos und dicke Farbbalken erfüllen das nicht und bleiben unberührt.
    static func removeEdgeLines(_ cg: CGImage) -> CGImage {
        let w = cg.width, h = cg.height
        guard w > 200, h > 200,
              let gc = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                 space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue),
              let gdata = gc.data else { return cg }
        gc.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        let px = gdata.bindMemory(to: UInt8.self, capacity: w * h)
        let scale = Double(max(w, h)) / 2338.0
        let maxThick = max(5, Int(8.0 * scale))

        func xy(_ side: Int, _ d: Int, _ p: Int) -> (Int, Int) {
            switch side {
            case 0: return (p, d)
            case 1: return (p, h - 1 - d)
            case 2: return (d, p)
            default: return (w - 1 - d, p)
            }
        }
        var erase: [(Int, Int, Int)] = []   // Seite, Position, Tiefe bis (einschließlich)

        for side in 0..<4 {
            let along = side < 2 ? w : h
            let across = side < 2 ? h : w
            let band = Int(Double(across) * 0.026)
            func lum(_ d: Int, _ p: Int) -> Int {
                if d < 0 || d >= across { return 255 }
                let (x, y) = xy(side, d, p); return Int(px[y * w + x])
            }

            // 1. Dunkle, dünne Stellen je Position
            var first = [Int](repeating: -1, count: along)
            for p in 0..<along {
                var d = 0
                while d < band && lum(d, p) >= 110 { d += 1 }
                if d >= band { continue }
                var e = d
                while e < band + maxThick && lum(e, p) < 160 { e += 1 }
                if e - d > maxThick { continue }
                first[p] = d
            }
            // 2. Glatte dunkle Abschnitte von mindestens 12 % der Kante
            var p = 0
            while p < along {
                if first[p] < 0 { p += 1; continue }
                var lastY = first[p], lastValid = p, gap = 0, q = p
                while q + 1 < along {
                    let n = q + 1
                    if first[n] >= 0 && abs(first[n] - lastY) <= 2 { lastY = first[n]; lastValid = n; gap = 0 }
                    else { gap += 1; if gap > 4 { break } }
                    q = n
                }
                if lastValid - p + 1 >= Int(Double(along) * 0.12) {
                    // 3. Linie entlang der Kante in beide Richtungen verfolgen, auch wo sie blass wird
                    var path = [Int: Int]()   // Position -> Tiefe der Linienmitte
                    for k in p...lastValid where first[k] >= 0 { path[k] = first[k] }
                    func follow(from start: Int, step: Int) {
                        var y = first[start] >= 0 ? first[start] : lastY
                        var k = start, miss = 0
                        while true {
                            k += step
                            if k < 0 || k >= along { break }
                            var best = 255, by = y
                            for dy in -3...3 { let v = lum(y + dy, k); if v < best { best = v; by = y + dy } }
                            if best < 240 { y = by; path[k] = y; miss = 0 }
                            else { miss += 1; if miss > 8 { break } }
                        }
                    }
                    follow(from: p, step: -1)
                    follow(from: lastValid, step: 1)
                    for (k, y) in path {
                        var e = y
                        while e < y + maxThick && lum(e + 1, k) < 240 { e += 1 }
                        erase.append((side, k, e + 2))
                    }
                }
                p = lastValid + 1
            }
        }
        if erase.isEmpty { return cg }

        guard let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                space: srgb, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue),
              let cdata = c.data else { return cg }
        c.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        let bytesPerRow = c.bytesPerRow
        let base = cdata.bindMemory(to: UInt8.self, capacity: bytesPerRow * h)
        for (side, p, depth) in erase {
            for d in 0...depth {
                let (x, y) = xy(side, d, p)
                guard x >= 0, x < w, y >= 0, y < h else { continue }
                let o = y * bytesPerRow + x * 4
                base[o] = 255; base[o + 1] = 255; base[o + 2] = 255
            }
        }
        return c.makeImage() ?? cg
    }

    /// Streicht den äußersten Rand weiß, damit dünne dunkle Scannerkanten verschwinden.
    static func whitenEdges(_ cg: CGImage, width: Int) -> CGImage {
        guard let c = CGContext(data: nil, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: 0,
                                space: srgb, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return cg }
        let full = CGRect(x: 0, y: 0, width: cg.width, height: cg.height)
        c.draw(cg, in: full)
        c.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        let w = CGFloat(width)
        c.fill(CGRect(x: 0, y: 0, width: full.width, height: w))
        c.fill(CGRect(x: 0, y: full.height - w, width: full.width, height: w))
        c.fill(CGRect(x: 0, y: 0, width: w, height: full.height))
        c.fill(CGRect(x: full.width - w, y: 0, width: w, height: full.height))
        return c.makeImage() ?? cg
    }

    // MARK: Leerseiten

    static func isBlank(_ cg: CGImage) -> Bool {
        let maxSide = 800.0
        let scale = min(1.0, maxSide / Double(max(cg.width, cg.height)))
        let w = max(8, Int(Double(cg.width) * scale)), h = max(8, Int(Double(cg.height) * scale))
        guard let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue),
              let data = c.data else { return false }
        c.interpolationQuality = .high
        c.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        let px = data.bindMemory(to: UInt8.self, capacity: w * h)

        let mx = Int(Double(w) * 0.04), my = Int(Double(h) * 0.04)
        var hist = [Int](repeating: 0, count: 256)
        var total = 0
        for y in my..<(h - my) {
            for x in mx..<(w - mx) {
                hist[Int(px[y * w + x])] += 1
                total += 1
            }
        }
        guard total > 0 else { return false }
        // Papierhelligkeit = 90. Perzentil
        var acc = 0, ref = 255
        for v in 0..<256 {
            acc += hist[v]
            if Double(acc) >= Double(total) * 0.9 { ref = v; break }
        }
        let limit = max(0, ref - 70)
        var dark = 0
        for v in 0..<limit { dark += hist[v] }
        return Double(dark) / Double(total) < 0.0003
    }

    // MARK: Texterkennung

    private static func downscaled(_ cg: CGImage, maxSide: Int) -> CGImage {
        let scale = min(1.0, Double(maxSide) / Double(max(cg.width, cg.height)))
        if scale >= 1.0 { return cg }
        let w = max(1, Int(Double(cg.width) * scale)), h = max(1, Int(Double(cg.height) * scale))
        guard let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                space: srgb, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return cg }
        c.interpolationQuality = .high
        c.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        return c.makeImage() ?? cg
    }

    private static func textScore(_ cg: CGImage, _ o: CGImagePropertyOrientation) -> Int {
        let req = VNRecognizeTextRequest()
        req.recognitionLevel = .fast
        req.usesLanguageCorrection = false
        req.recognitionLanguages = isGerman ? ["de-DE", "en-US"] : ["en-US", "de-DE"]
        let handler = VNImageRequestHandler(cgImage: cg, orientation: o, options: [:])
        guard (try? handler.perform([req])) != nil, let results = req.results else { return 0 }
        var score = 0
        for r in results {
            guard let top = r.topCandidates(1).first, top.confidence > 0.4 else { continue }
            score += top.string.filter { $0.isLetter }.count
        }
        return score
    }

    /// Liefert die Drehung, mit der der Text aufrecht steht. nil = so lassen.
    static func uprightOrientation(_ cg: CGImage) -> CGImagePropertyOrientation? {
        let small = downscaled(cg, maxSide: 1400)
        let s0 = textScore(small, .up)
        if s0 >= 25 { return nil }
        var best: (CGImagePropertyOrientation, Int)? = nil
        for o in [CGImagePropertyOrientation.right, .down, .left] {
            let s = textScore(small, o)
            if best == nil || s > best!.1 { best = (o, s) }
        }
        if let b = best, b.1 >= 15, b.1 > s0 * 2 { return b.0 }
        return nil
    }

    /// Lädt die Texterkennung schon beim Start, damit sie beim Speichern sofort bereit ist.
    static func warmUp() {
        guard let c = CGContext(data: nil, width: 400, height: 200, bitsPerComponent: 8, bytesPerRow: 0,
                                space: srgb, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return }
        c.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        c.fill(CGRect(x: 0, y: 0, width: 400, height: 200))
        guard let img = c.makeImage() else { return }
        _ = textScore(img, .up)
        _ = recognize(img)
    }

    static func recognize(_ cg: CGImage) -> [TextLine] {
        let req = VNRecognizeTextRequest()
        req.recognitionLevel = .accurate
        req.usesLanguageCorrection = true
        req.recognitionLanguages = isGerman ? ["de-DE", "en-US"] : ["en-US", "de-DE"]
        let handler = VNImageRequestHandler(cgImage: cg, options: [:])
        guard (try? handler.perform([req])) != nil, let results = req.results else { return [] }
        return results.compactMap { r in
            guard let top = r.topCandidates(1).first, !top.string.isEmpty else { return nil }
            return TextLine(text: top.string, box: r.boundingBox)
        }
    }
}
