import AppKit
import CoreText

// Finder uses a fixed 720 × 460 pt canvas; draw at 2× for Retina displays.
let output = CommandLine.arguments[1]
for path in CommandLine.arguments.dropFirst(2) {
    CTFontManagerRegisterFontsForURL(URL(fileURLWithPath: path) as CFURL, .process, nil)
}
let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1440, pixelsHigh: 920,
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
bitmap.size = NSSize(width: 720, height: 460)
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
NSColor(srgbRed: 0.984, green: 0.984, blue: 0.980, alpha: 1).setFill()
NSRect(x: 0, y: 0, width: 720, height: 460).fill()
func text(_ value: String, x: CGFloat, top: CGFloat, size: CGFloat, color: CGFloat = 0.10, serif: Bool = false) {
    let font = serif ? (NSFont(name: "Newsreader-Regular", size: size) ?? NSFont(name: "Georgia", size: size)!) : NSFont.systemFont(ofSize: size)
    (value as NSString).draw(at: NSPoint(x: x, y: 460-top-size*1.35), withAttributes: [.font: font, .foregroundColor: NSColor(white: color, alpha: 1)])
}
text("GLANCE", x: 44, top: 30, size: 19, serif: true)
text("DICT", x: 132, top: 30, size: 19, color: 0.43, serif: true)
text("一眼词典", x: 44, top: 61, size: 11, color: 0.43)
text("一眼，就懂。", x: 44, top: 108, size: 36, serif: true)
text("拖动 GlanceDict 到 Applications，即可安装。", x: 46, top: 170, size: 13, color: 0.37)
let line = NSBezierPath()
line.move(to: NSPoint(x: 44, y: 252)); line.line(to: NSPoint(x: 676, y: 252))
NSColor(white: 0, alpha: 0.10).setStroke(); line.lineWidth = 0.5; line.stroke()
let arrow = NSBezierPath()
arrow.move(to: NSPoint(x: 325, y: 163)); arrow.line(to: NSPoint(x: 395, y: 163))
arrow.move(to: NSPoint(x: 387, y: 170)); arrow.line(to: NSPoint(x: 395, y: 163)); arrow.line(to: NSPoint(x: 387, y: 156))
NSColor(white: 0.55, alpha: 1).setStroke(); arrow.lineWidth = 1.2; arrow.stroke()
text("macOS 15+  ·  Apple Silicon & Intel", x: 44, top: 416, size: 11, color: 0.43)
text("没有广告，没有弹窗，只有释义。", x: 480, top: 416, size: 11, color: 0.43)
NSGraphicsContext.restoreGraphicsState()
try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: output))
