import SwiftUI

/// Miniatura del panel izquierdo de Rendimiento.
struct MiniGraph: View {
    var values: [Double]
    var secondary: [Double]? = nil
    var color: Color
    var maxValue: Double? = 100

    var body: some View {
        UsageGraph(values: values, secondary: secondary, maxValue: maxValue, color: color, gridDensity: 1)
            .frame(width: 70, height: 45)
    }
}
