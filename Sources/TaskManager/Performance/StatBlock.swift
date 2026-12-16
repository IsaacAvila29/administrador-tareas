import SwiftUI

struct StatBlock: View {
    let label: String
    let value: String
    var large = true

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label).font(Theme.font(12)).foregroundStyle(Theme.secondaryText)
                .lineLimit(1).fixedSize()
            Text(value).font(Theme.font(large ? 22 : 12)).foregroundStyle(.black)
                .lineLimit(1).fixedSize()
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Tabla etiqueta / valor de la derecha (Velocidad máxima, Sockets…).
struct InfoTable: View {
    let rows: [(String, String)]

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 2) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                GridRow {
                    Text(row.0 + ":").foregroundStyle(Theme.secondaryText).lineLimit(1).fixedSize()
                    Text(row.1).foregroundStyle(.black).lineLimit(1).fixedSize()
                }
                .font(Theme.font(12))
            }
        }
    }
}

struct DetailHeader: View {
    let title: String
    let subtitle: String

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(Theme.font(30, weight: .light)).lineLimit(1).minimumScaleFactor(0.6)
                .layoutPriority(1)
            Spacer(minLength: 12)
            Text(subtitle).font(Theme.font(16, weight: .light)).lineLimit(1).minimumScaleFactor(0.75)
                .truncationMode(.middle)
        }
        .foregroundStyle(.black)
    }
}

/// Rótulos encima y debajo de una gráfica: "% de uso en 60 segundos" … "100%", "60 segundos" … "0".
struct GraphCaption: View {
    let leading: String
    let trailing: String

    var body: some View {
        HStack {
            Text(leading)
            Spacer()
            Text(trailing)
        }
        .font(Theme.font(11))
        .foregroundStyle(Theme.secondaryText)
    }
}
