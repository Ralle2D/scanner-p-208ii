// Zeichnet das App-Icon (Variante A mit Geräteform) in allen Größen und baut AppIcon.icns.
// Aufruf: swift make_icon.swift
import Foundation
import AppKit

func color(_ hex: UInt32) -> CGColor {
    CGColor(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
}

func draw(size: Int) -> CGImage {
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let canvas = CGFloat(size)
    // macOS-Vorlage: Symbolfläche 80,5 % der Leinwand, mittig; Entwurf ist 130 Einheiten breit
    let side = canvas * 0.805
    let s = side / 130
    let origin = (canvas - side) / 2
    ctx.translateBy(x: origin, y: canvas - origin)
    ctx.scaleBy(x: s, y: -s)

    func rrect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat, _ c: UInt32) {
        ctx.setFillColor(color(c))
        ctx.addPath(CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: r, cornerHeight: r, transform: nil))
        ctx.fillPath()
    }
    func dot(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ c: UInt32) {
        ctx.setFillColor(color(c))
        ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
    }

    // Hintergrund mit weichem Schatten
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -2.2), blur: 5, color: CGColor(gray: 0, alpha: 0.35))
    rrect(0, 0, 130, 130, 30, 0x2563EB)
    ctx.restoreGState()

    rrect(34, 14, 62, 82, 4, 0xFFFFFF)              // Blatt
    rrect(43, 26, 44, 4, 2, 0xCBD5E1)
    rrect(43, 36, 34, 4, 2, 0xCBD5E1)
    rrect(43, 62, 44, 4, 2, 0xCBD5E1)
    rrect(43, 72, 28, 4, 2, 0xCBD5E1)
    rrect(20, 46, 90, 6, 3, 0x22D3EE)                // Scanlinie
    dot(22, 49, 5, 0xFF00CC)
    dot(108, 49, 5, 0xFF00CC)
    rrect(16, 84, 98, 30, 9, 0x1E293B)              // Scanner
    rrect(24, 91, 82, 5, 2.5, 0x0B1220)             // Einzugsschlitz
    dot(100, 105, 2.5, 0x22D3EE)                    // Betriebsleuchte
    return ctx.makeImage()!
}

func png(_ img: CGImage, to url: URL) {
    let rep = NSBitmapImageRep(cgImage: img)
    try! rep.representation(using: .png, properties: [:])!.write(to: url)
}

let dir = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let set = dir.appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: set)
try! FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
let files: [(String, Int)] = [
    ("icon_16x16.png", 16), ("icon_16x16@2x.png", 32), ("icon_32x32.png", 32), ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128), ("icon_128x128@2x.png", 256), ("icon_256x256.png", 256), ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512), ("icon_512x512@2x.png", 1024)
]
for (name, size) in files { png(draw(size: size), to: set.appendingPathComponent(name)) }
png(draw(size: 1024), to: dir.appendingPathComponent("AppIcon-1024.png"))
print("Iconset fertig")
