import AppKit
import CoreGraphics
import Foundation

// Renders a 1024×1024 macOS app icon: a glowing gauge ring on a dark
// liquid-glass squircle. Usage: swift render_icon.swift <output.png>

let outPath = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon_1024.png"
let px = 1024
let cs = CGColorSpaceCreateDeviceRGB()
guard let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8,
                          bytesPerRow: 0, space: cs,
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
    fatalError("no context")
}

let S = CGFloat(px)
func col(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(red: r / 255, green: g / 255, blue: b / 255, alpha: a)
}

// Squircle with transparent margin (macOS icon grid).
let margin: CGFloat = 96
let rect = CGRect(x: margin, y: margin, width: S - 2 * margin, height: S - 2 * margin)
let radius = rect.width * 0.2237
let squircle = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)

// --- background glass ---
ctx.saveGState()
ctx.addPath(squircle); ctx.clip()

let bg = [col(46, 49, 82), col(13, 14, 24)] as CFArray
let bgGrad = CGGradient(colorsSpace: cs, colors: bg, locations: [0, 1])!
ctx.drawLinearGradient(bgGrad,
                       start: CGPoint(x: rect.midX, y: rect.maxY),
                       end: CGPoint(x: rect.midX, y: rect.minY), options: [])

// soft top highlight (glass sheen)
let sheen = [col(255, 255, 255, 0.20), col(255, 255, 255, 0)] as CFArray
let sheenGrad = CGGradient(colorsSpace: cs, colors: sheen, locations: [0, 1])!
ctx.drawRadialGradient(sheenGrad,
                       startCenter: CGPoint(x: rect.midX, y: rect.maxY - 30), startRadius: 0,
                       endCenter: CGPoint(x: rect.midX, y: rect.maxY - 30), endRadius: rect.width * 0.75,
                       options: [])
ctx.restoreGState()

// --- gauge ---
let center = CGPoint(x: rect.midX, y: rect.midY)
let r = rect.width * 0.30
let lw = rect.width * 0.085
let topAngle = CGFloat.pi / 2          // top of circle (y-up space)
let fraction: CGFloat = 0.67

// track
ctx.setLineCap(.round)
ctx.setLineWidth(lw)
ctx.setStrokeColor(col(255, 255, 255, 0.10))
ctx.addArc(center: center, radius: r, startAngle: 0, endAngle: .pi * 2, clockwise: false)
ctx.strokePath()

// coral glow base
ctx.saveGState()
ctx.setShadow(offset: .zero, blur: 55, color: col(255, 107, 94, 0.9))
ctx.setStrokeColor(col(255, 107, 94, 1))
ctx.setLineWidth(lw)
ctx.setLineCap(.round)
ctx.addArc(center: center, radius: r, startAngle: topAngle,
           endAngle: topAngle - fraction * .pi * 2, clockwise: true)
ctx.strokePath()
ctx.restoreGState()

// amber→coral gradient arc on top
func lerp(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat { a + (b - a) * t }
let amber = (255.0, 175.0, 50.0), coral = (255.0, 107.0, 94.0)
let segments = 140
ctx.setLineCap(.round)
ctx.setLineWidth(lw)
for i in 0..<segments {
    let t0 = CGFloat(i) / CGFloat(segments)
    let t1 = CGFloat(i + 1) / CGFloat(segments)
    let t = (t0 + t1) / 2
    ctx.setStrokeColor(col(lerp(amber.0, coral.0, t), lerp(amber.1, coral.1, t), lerp(amber.2, coral.2, t)))
    ctx.addArc(center: center, radius: r,
               startAngle: topAngle - t0 * fraction * .pi * 2,
               endAngle: topAngle - t1 * fraction * .pi * 2, clockwise: true)
    ctx.strokePath()
}

// glossy rim on the squircle edge
ctx.addPath(squircle)
ctx.setLineWidth(2.5)
ctx.setStrokeColor(col(255, 255, 255, 0.16))
ctx.strokePath()

// --- write PNG ---
guard let image = ctx.makeImage() else { fatalError("no image") }
let rep = NSBitmapImageRep(cgImage: image)
guard let data = rep.representation(using: .png, properties: [:]) else { fatalError("no png") }
try! data.write(to: URL(fileURLWithPath: outPath))
print("wrote \(outPath)")
