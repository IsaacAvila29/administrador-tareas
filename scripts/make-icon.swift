// Genera el ícono (PNG 1024x1024): monitor oscuro con gráfica verde, estilo Administrador de tareas.
import AppKit

let size: CGFloat = 1024
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon.png"
let image = NSImage(size: NSSize(width: size, height: size))
image.lockFocus()
let body = NSRect(x: 90, y: 200, width: 844, height: 640)
NSColor(calibratedWhite: 0.12, alpha: 1).setFill()
NSBezierPath(roundedRect: body, xRadius: 70, yRadius: 70).fill()
NSColor(calibratedWhite: 0.25, alpha: 1).setFill()
NSBezierPath(rect: NSRect(x: 440, y: 120, width: 144, height: 90)).fill()
NSBezierPath(roundedRect: NSRect(x: 320, y: 90, width: 384, height: 50), xRadius: 20, yRadius: 20).fill()
let screen = body.insetBy(dx: 60, dy: 60)
NSColor(calibratedRed: 0.03, green: 0.16, blue: 0.05, alpha: 1).setFill()
NSBezierPath(rect: screen).fill()
NSColor(calibratedRed: 0.1, green: 0.35, blue: 0.12, alpha: 1).setStroke()
for i in 1..<6 {
    let grid = NSBezierPath()
    grid.lineWidth = 3
    let y = screen.minY + screen.height * CGFloat(i) / 6
    grid.move(to: NSPoint(x: screen.minX, y: y)); grid.line(to: NSPoint(x: screen.maxX, y: y))
    let x = screen.minX + screen.width * CGFloat(i) / 6
    grid.move(to: NSPoint(x: x, y: screen.minY)); grid.line(to: NSPoint(x: x, y: screen.maxY))
    grid.stroke()
}
let pts: [CGFloat] = [0.3, 0.45, 0.38, 0.7, 0.55, 0.8, 0.5, 0.65]
let line = NSBezierPath()
line.lineWidth = 26
line.lineJoinStyle = .round
for (i, y) in pts.enumerated() {
    let p = NSPoint(x: screen.minX + screen.width * CGFloat(i) / CGFloat(pts.count - 1),
                    y: screen.minY + screen.height * y)
    i == 0 ? line.move(to: p) : line.line(to: p)
}
NSColor(calibratedRed: 0.3, green: 0.9, blue: 0.3, alpha: 1).setStroke()
line.stroke()
image.unlockFocus()
let rep = NSBitmapImageRep(data: image.tiffRepresentation!)!
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
