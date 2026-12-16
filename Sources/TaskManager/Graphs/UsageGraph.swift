import SwiftUI
import TaskManagerCore

/// Gráfica estilo Windows 10: cuadrícula, línea de 1 px y relleno translúcido.
struct UsageGraph: View {
    var values: [Double]
    var secondary: [Double]? = nil   // línea punteada (escritura / enviar)
    var maxValue: Double? = 100      // nil = escala automática
    var color: Color
    var label: String? = nil         // texto pequeño dentro, arriba a la izquierda (p. ej. "P1")
    var gridDensity = 10

    var body: some View {
        Canvas { ctx, size in
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: 0.5, dy: 0.5)
            ctx.fill(Path(rect), with: .color(.white))

            var grid = Path()
            for i in 1..<gridDensity {
                let y = rect.minY + rect.height * CGFloat(i) / CGFloat(gridDensity)
                grid.move(to: CGPoint(x: rect.minX, y: y)); grid.addLine(to: CGPoint(x: rect.maxX, y: y))
            }
            let cols = max(1, Int((rect.width / max(1, rect.height / CGFloat(gridDensity))).rounded()))
            for i in 1..<max(2, cols) {
                let x = rect.minX + rect.width * CGFloat(i) / CGFloat(max(2, cols))
                grid.move(to: CGPoint(x: x, y: rect.minY)); grid.addLine(to: CGPoint(x: x, y: rect.maxY))
            }
            ctx.stroke(grid, with: .color(color.opacity(0.15)), lineWidth: 1)

            let top = scale
            if let secondary {
                ctx.stroke(linePath(secondary, in: rect, top: top), with: .color(color),
                           style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
            }
            let line = linePath(values, in: rect, top: top)
            var fill = line
            fill.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            fill.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            fill.closeSubpath()
            ctx.fill(fill, with: .color(color.opacity(0.1)))
            ctx.stroke(line, with: .color(color), lineWidth: 1)

            ctx.stroke(Path(rect), with: .color(color), lineWidth: 1)
            if let label {
                ctx.draw(Text(label).font(.system(size: 9)).foregroundStyle(Theme.secondaryText),
                         at: CGPoint(x: rect.minX + 4, y: rect.minY + 3), anchor: .topLeading)
            }
        }
    }

    var scale: Double {
        if let maxValue { return maxValue }
        return niceCeiling(max(values.max() ?? 0, secondary?.max() ?? 0))
    }

    private func linePath(_ data: [Double], in rect: CGRect, top: Double) -> Path {
        var p = Path()
        guard data.count > 1, top > 0 else { return p }
        let step = rect.width / CGFloat(data.count - 1)
        for (i, v) in data.enumerated() {
            let clamped = min(max(v, 0), top)
            let pt = CGPoint(x: rect.minX + CGFloat(i) * step, y: rect.maxY - rect.height * CGFloat(clamped / top))
            i == 0 ? p.move(to: pt) : p.addLine(to: pt)
        }
        return p
    }
}
