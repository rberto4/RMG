import AppKit
import CoreGraphics
import ImageIO

// Uso: make-icon <controller.png> <uscita-1024.png>  (vedi Tools/make-icon.sh)

let args = CommandLine.arguments
let out = args[2]
let S: CGFloat = 1024
let cs = CGColorSpace(name: CGColorSpace.displayP3)!
let ctx = CGContext(data: nil, width: Int(S), height: Int(S), bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
func c(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor { CGColor(colorSpace: cs, components: [r, g, b, a])! }

// Griglia icone macOS: riquadro 824×824 centrato, raggio ~185.
let rect = CGRect(x: 100, y: 100, width: 824, height: 824)
// Superellisse (angoli continui come le icone Apple)
let shape: CGPath = {
    let p = CGMutablePath(); let n: CGFloat = 5; let a = rect.width / 2; let cx = rect.midX, cy = rect.midY
    for i in 0...720 {
        let t = CGFloat(i) / 720 * 2 * .pi
        let ct = cos(t), st = sin(t)
        let x = cx + a * (ct < 0 ? -1 : 1) * pow(abs(ct), 2 / n)
        let y = cy + a * (st < 0 ? -1 : 1) * pow(abs(st), 2 / n)
        i == 0 ? p.move(to: CGPoint(x: x, y: y)) : p.addLine(to: CGPoint(x: x, y: y))
    }
    p.closeSubpath(); return p
}()

// Ombra esterna
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: c(0.1, 0, 0.2, 0.45))
ctx.addPath(shape); ctx.setFillColor(c(0.4, 0.2, 0.8)); ctx.fillPath()
ctx.restoreGState()

// Sfondo: gradiente viola (alto più chiaro, basso più profondo)
ctx.saveGState()
ctx.addPath(shape); ctx.clip()
let bg = CGGradient(colorsSpace: cs, colors: [c(0.70, 0.45, 1.0), c(0.48, 0.22, 0.93), c(0.27, 0.08, 0.62)] as CFArray, locations: [0, 0.5, 1])!
ctx.drawLinearGradient(bg, start: CGPoint(x: 300, y: 924), end: CGPoint(x: 724, y: 100), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
// Bagliore radiale in alto a sinistra
let glow = CGGradient(colorsSpace: cs, colors: [c(1, 0.85, 1, 0.55), c(1, 0.85, 1, 0)] as CFArray, locations: [0, 1])!
ctx.drawRadialGradient(glow, startCenter: CGPoint(x: 320, y: 860), startRadius: 0, endCenter: CGPoint(x: 320, y: 860), endRadius: 520, options: [])
// Riflesso vetro nella metà alta
let sheen = CGGradient(colorsSpace: cs, colors: [c(1, 1, 1, 0.28), c(1, 1, 1, 0.0)] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(sheen, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 560), options: [])
ctx.restoreGState()

// Bordo luminoso (liquid glass): linea chiara in alto che sfuma in basso
ctx.saveGState()
ctx.addPath(shape); ctx.setLineWidth(6); ctx.replacePathWithStrokedPath(); ctx.clip()
let rim = CGGradient(colorsSpace: cs, colors: [c(1, 1, 1, 0.85), c(1, 1, 1, 0.15), c(1, 1, 1, 0.45)] as CFArray, locations: [0, 0.55, 1])!
ctx.drawLinearGradient(rim, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
ctx.restoreGState()

// Controller con ombra morbida
// Letto a piena risoluzione (la PNG sorgente è 4096 px) e ridotto qui con interpolazione alta.
let source = CGImageSourceCreateWithURL(URL(filePath: args[1]) as CFURL, nil)!
let cg = CGImageSourceCreateImageAtIndex(source, 0, nil)!
let size: CGFloat = 690
let dst = CGRect(x: (S - size) / 2, y: (S - size) / 2 - 6, width: size, height: size)
ctx.saveGState()
ctx.interpolationQuality = .high
ctx.setShadow(offset: CGSize(width: 0, height: -22), blur: 40, color: c(0.08, 0, 0.18, 0.55))
ctx.draw(cg, in: dst)
ctx.restoreGState()

let img = ctx.makeImage()!
let rep = NSBitmapImageRep(cgImage: img)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(filePath: out))
