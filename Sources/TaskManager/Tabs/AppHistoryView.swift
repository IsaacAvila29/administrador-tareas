import SwiftUI

struct AppHistoryView: View {
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(["Nombre", "Tiempo de CPU", "Red", "Red de uso medido", "Actualizaciones de iconos"],
                        id: \.self) { title in
                    Text(title)
                        .font(Theme.font(12))
                        .foregroundStyle(Theme.secondaryText)
                        .lineLimit(1)
                        .padding(.horizontal, 6)
                        .frame(maxWidth: title == "Nombre" ? .infinity : 110, alignment: .leading)
                }
            }
            .frame(height: 30)
            Rectangle().fill(Theme.border).frame(height: 1)
            Text("El historial de aplicaciones no está disponible en macOS.")
                .font(Theme.font(12))
                .foregroundStyle(Theme.secondaryText)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
