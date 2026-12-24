import Cocoa
import CoreGraphics

let size = 1024
let ctx = CGContext(
    data: nil,
    width: size,
    height: size,
    bitsPerComponent: 8,
    bytesPerRow: 0,
    space: CGColorSpaceCreateDeviceRGB(),
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
)!

let rect = CGRect(x: 0, y: 0, width: size, height: size)

// Fundo: squircle estilo macOS, gradiente azul -> roxo
let cornerRadius = CGFloat(size) * 0.2237
let bgPath = CGPath(roundedRect: rect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
ctx.addPath(bgPath)
ctx.clip()

let colors = [
    CGColor(red: 0.30, green: 0.49, blue: 1.00, alpha: 1.0),
    CGColor(red: 0.49, green: 0.33, blue: 0.98, alpha: 1.0)
] as CFArray
let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1])!
ctx.drawLinearGradient(
    gradient,
    start: CGPoint(x: 0, y: size),
    end: CGPoint(x: size, y: 0),
    options: []
)

// Subtil brilho no topo
ctx.resetClip()
ctx.addPath(bgPath)
ctx.clip()
let shineColors = [
    CGColor(red: 1, green: 1, blue: 1, alpha: 0.12),
    CGColor(red: 1, green: 1, blue: 1, alpha: 0.0)
] as CFArray
let shineGradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: shineColors, locations: [0, 1])!
ctx.drawLinearGradient(shineGradient, start: CGPoint(x: 0, y: size), end: CGPoint(x: 0, y: Double(size) * 0.4), options: [])

// Envelope
let envW = CGFloat(size) * 0.58
let envH = envW * 0.70
let envX = (CGFloat(size) - envW) / 2
let envY = (CGFloat(size) - envH) / 2 - CGFloat(size) * 0.02
let envRect = CGRect(x: envX, y: envY, width: envW, height: envH)
let envRadius = envW * 0.09

// sombra suave do envelope
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -size / 90), blur: CGFloat(size) * 0.035, color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.25))
ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
let envPath = CGPath(roundedRect: envRect, cornerWidth: envRadius, cornerHeight: envRadius, transform: nil)
ctx.addPath(envPath)
ctx.fillPath()
ctx.restoreGState()

// aba do envelope (triângulo superior) em tom ligeiramente mais escuro
ctx.saveGState()
ctx.addPath(envPath)
ctx.clip()
ctx.setFillColor(CGColor(red: 0.85, green: 0.88, blue: 0.97, alpha: 1))
let flap = CGMutablePath()
flap.move(to: CGPoint(x: envRect.minX, y: envRect.maxY))
flap.addLine(to: CGPoint(x: envRect.midX, y: envRect.midY + envH * 0.06))
flap.addLine(to: CGPoint(x: envRect.maxX, y: envRect.maxY))
flap.closeSubpath()
ctx.addPath(flap)
ctx.fillPath()

// linhas da aba
ctx.setStrokeColor(CGColor(red: 0.55, green: 0.60, blue: 0.85, alpha: 1))
ctx.setLineWidth(CGFloat(size) * 0.012)
ctx.setLineCap(.round)
ctx.setLineJoin(.round)
let flapLines = CGMutablePath()
flapLines.move(to: CGPoint(x: envRect.minX, y: envRect.maxY))
flapLines.addLine(to: CGPoint(x: envRect.midX, y: envRect.midY + envH * 0.06))
flapLines.addLine(to: CGPoint(x: envRect.maxX, y: envRect.maxY))
ctx.addPath(flapLines)
ctx.strokePath()
ctx.restoreGState()

// badge vermelho (não lidos) no canto superior direito
let badgeR = CGFloat(size) * 0.145
let badgeCenter = CGPoint(x: envRect.maxX + badgeR * 0.15, y: envRect.maxY - badgeR * 0.1)
ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
ctx.addArc(center: badgeCenter, radius: badgeR + CGFloat(size) * 0.018, startAngle: 0, endAngle: .pi * 2, clockwise: true)
ctx.fillPath()
ctx.setFillColor(CGColor(red: 0.98, green: 0.25, blue: 0.28, alpha: 1))
ctx.addArc(center: badgeCenter, radius: badgeR, startAngle: 0, endAngle: .pi * 2, clockwise: true)
ctx.fillPath()

guard let cgImage = ctx.makeImage() else {
    fatalError("Falha ao gerar imagem")
}

let rep = NSBitmapImageRep(cgImage: cgImage)
guard let data = rep.representation(using: .png, properties: [:]) else {
    fatalError("Falha ao codificar PNG")
}

let outputPath = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon_1024.png"
try! data.write(to: URL(fileURLWithPath: outputPath))
print("Ícone gravado em \(outputPath)")
