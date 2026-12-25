import AppKit

let destination = URL(fileURLWithPath: ".build/App.iconset", isDirectory: true)
try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)

for side in [16, 32, 128, 256, 512] {
    for mult in [1, 2] {
        let n = side * mult
        let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        let context = NSGraphicsContext(bitmapImageRep: bitmap)!
        NSGraphicsContext.current = context
        let c = context.cgContext
        c.scaleBy(x: CGFloat(n) / 1024, y: CGFloat(n) / 1024)
        let tile = NSBezierPath(
            roundedRect: NSRect(x: 92, y: 92, width: 840, height: 840), xRadius: 188, yRadius: 188)
        NSGradient(
            starting: NSColor(red: 0.12, green: 0.53, blue: 1, alpha: 1),
            ending: NSColor(red: 0.10, green: 0.10, blue: 0.49, alpha: 1))!.draw(in: tile, angle: -65)
        c.setLineCap(.round)
        c.setLineWidth(88)
        c.setStrokeColor(NSColor.white.cgColor)
        c.move(to: CGPoint(x: 598, y: 418))
        c.addLine(to: CGPoint(x: 748, y: 268))
        c.strokePath()
        c.setLineCap(.butt)
        for (a, b, color) in [
            (0.05, 1.52, NSColor.systemMint), (1.62, 3.37, NSColor.cyan), (3.47, 6.23, NSColor.white),
        ] {
            c.setStrokeColor(color.cgColor)
            c.addArc(
                center: CGPoint(x: 461, y: 555), radius: 197, startAngle: a, endAngle: b, clockwise: false)
            c.strokePath()
        }
        let suffix = mult == 2 ? "@2x" : ""
        try bitmap.representation(using: .png, properties: [:])!.write(
            to: destination.appendingPathComponent("icon_\(side)x\(side)\(suffix).png"))
    }
}
