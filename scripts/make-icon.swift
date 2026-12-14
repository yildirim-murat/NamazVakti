// Uygulama ikonunu çizer (1024×1024). Hilal ve yıldızlar elle çizilir; SF Symbols kullanılmaz.
//   swift scripts/make-icon.swift <çıktı.png>          → arka planlı tam ikon (eski .icns için)
//   swift scripts/make-icon.swift <çıktı.png> --layer  → yalnızca ön katman (AppIcon.icon için)
// Yeniden üretmek için: scripts/make-icon.sh
import AppKit

let size: CGFloat = 1024
let output = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon.png"
let layerOnly = CommandLine.arguments.contains("--layer")

let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(
        red: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: alpha
    )
}

if !layerOnly {
// Arka plan: macOS ikon ızgarasına uygun yuvarlatılmış kare, gece mavisi gradyan.
let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
let tilePath = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: color(0x000000, 0.35))
ctx.addPath(tilePath)
ctx.setFillColor(color(0x0E1638))
ctx.fillPath()
ctx.restoreGState()

ctx.saveGState()
ctx.addPath(tilePath)
ctx.clip()
let background = CGGradient(
    colorsSpace: CGColorSpaceCreateDeviceRGB(),
    colors: [color(0x34489C), color(0x1A2660), color(0x0B1130)] as CFArray,
    locations: [0, 0.55, 1]
)!
ctx.drawLinearGradient(background, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
ctx.restoreGState()
} else {
    // AppIcon.icon tuvalinin tamamı karodur; ön katmanı karo ölçeğine büyüt.
    ctx.translateBy(x: 512, y: 512)
    ctx.scaleBy(x: 1024.0 / 824.0, y: 1024.0 / 824.0)
    ctx.translateBy(x: -512, y: -512)
}

// Hilal: büyük daireden kaydırılmış bir daire çıkarılır.
let moon = CGPath(ellipseIn: CGRect(x: 470 - 250, y: 490 - 250, width: 500, height: 500), transform: nil)
let cut = CGPath(ellipseIn: CGRect(x: 585 - 212, y: 560 - 212, width: 424, height: 424), transform: nil)
let crescent = moon.subtracting(cut)

ctx.saveGState()
ctx.setShadow(offset: .zero, blur: 40, color: color(0xFFE9A8, 0.45))
ctx.addPath(crescent)
ctx.clip()
let gold = CGGradient(
    colorsSpace: CGColorSpaceCreateDeviceRGB(),
    colors: [color(0xFFF6D6), color(0xF6CF6B)] as CFArray,
    locations: [0, 1]
)!
ctx.drawLinearGradient(gold, start: CGPoint(x: 300, y: 740), end: CGPoint(x: 600, y: 240), options: [])
ctx.restoreGState()

// Dört köşeli yıldız (parıltı).
func sparkle(at center: CGPoint, radius r: CGFloat) -> CGPath {
    let path = CGMutablePath()
    let points = [
        CGPoint(x: center.x, y: center.y + r), CGPoint(x: center.x + r, y: center.y),
        CGPoint(x: center.x, y: center.y - r), CGPoint(x: center.x - r, y: center.y),
    ]
    path.move(to: points[0])
    for i in 1...4 {
        path.addQuadCurve(to: points[i % 4], control: center)
    }
    path.closeSubpath()
    return path
}

ctx.setFillColor(color(0xFFF6D6))
for (center, radius) in [
    (CGPoint(x: 640, y: 610), CGFloat(78)),
    (CGPoint(x: 755, y: 470), CGFloat(44)),
    (CGPoint(x: 720, y: 735), CGFloat(34)),
] {
    ctx.addPath(sparkle(at: center, radius: radius))
    ctx.fillPath()
}

NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: output))
