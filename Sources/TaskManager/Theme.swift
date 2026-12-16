import SwiftUI

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: opacity)
    }
}

enum Theme {
    static let cpu = Color(hex: 0x117DBB)
    static let memory = Color(hex: 0x8B12AE)
    static let disk = Color(hex: 0x4DA60C)
    static let network = Color(hex: 0xA74F01)
    static let gpu = Color(hex: 0x3A96DD)

    static let border = Color(hex: 0xD9D9D9)
    static let lightBorder = Color(hex: 0xE5E5E5)
    static let selection = Color(hex: 0xCCE8FF)
    static let hover = Color(hex: 0xE5F3FF)
    static let inactiveTab = Color(hex: 0xF0F0F0)
    static let secondaryText = Color(hex: 0x6D6D6D)
    static let link = Color(hex: 0x0066CC)
    static let heat = Color(hex: 0xFFF4C4)
    static let heatStrong = Color(hex: 0xFFD666)

    static func font(_ size: CGFloat = 12, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight)
    }
}

/// Icono de la app: monitor con gráfica verde (se usa también para generar el .icns).
struct AppGlyph: View {
    var size: CGFloat = 16
    var body: some View {
        Canvas { ctx, s in
            let r = CGRect(origin: .zero, size: s).insetBy(dx: s.width * 0.06, dy: s.height * 0.12)
            ctx.fill(Path(roundedRect: r, cornerRadius: s.width * 0.08), with: .color(Color(hex: 0x1E1E1E)))
            let inner = r.insetBy(dx: s.width * 0.08, dy: s.height * 0.1)
            ctx.fill(Path(inner), with: .color(Color(hex: 0x0B2A0B)))
            var p = Path()
            let pts: [CGFloat] = [0.7, 0.55, 0.62, 0.3, 0.45, 0.2, 0.5, 0.35]
            for (i, y) in pts.enumerated() {
                let pt = CGPoint(x: inner.minX + inner.width * CGFloat(i) / CGFloat(pts.count - 1),
                                 y: inner.minY + inner.height * y)
                i == 0 ? p.move(to: pt) : p.addLine(to: pt)
            }
            ctx.stroke(p, with: .color(Color(hex: 0x4CE44C)), lineWidth: max(1, s.width * 0.06))
        }
        .frame(width: size, height: size)
    }
}
