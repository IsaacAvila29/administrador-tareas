import AppKit
import SwiftUI

struct TitleBar: View {
    @Environment(WindowRef.self) private var window

    var body: some View {
        HStack(spacing: 0) {
            AppGlyph(size: 16)
                .padding(.leading, 8)
                .padding(.trailing, 8)
            Text("Administrador de tareas")
                .font(Theme.font(12))
                .foregroundStyle(.black)
            Spacer(minLength: 0)
            CaptionButton(kind: .minimize) { window.minimize() }
            CaptionButton(kind: window.isZoomed ? .restore : .maximize) { window.toggleZoom() }
            CaptionButton(kind: .close) { window.close() }
        }
        .frame(height: 30)
        .background(Color.white)
        .background(WindowDragArea())
    }
}

struct CaptionButton: View {
    enum Kind { case minimize, maximize, restore, close }
    let kind: Kind
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            ZStack {
                Rectangle().fill(background)
                glyph.stroke(foreground, lineWidth: 1)
                    .frame(width: 10, height: 10)
            }
            .frame(width: 46, height: 30)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }

    private var background: Color {
        guard hover else { return .clear }
        return kind == .close ? Color(hex: 0xE81123) : Color(hex: 0xE5E5E5)
    }

    private var foreground: Color { hover && kind == .close ? .white : .black }

    private var glyph: Path {
        var p = Path()
        switch kind {
        case .minimize:
            p.move(to: CGPoint(x: 0, y: 5.5)); p.addLine(to: CGPoint(x: 10, y: 5.5))
        case .maximize:
            p.addRect(CGRect(x: 0.5, y: 0.5, width: 9, height: 9))
        case .restore:
            p.addRect(CGRect(x: 0.5, y: 2.5, width: 7, height: 7))
            p.move(to: CGPoint(x: 2.5, y: 2.5)); p.addLine(to: CGPoint(x: 2.5, y: 0.5))
            p.addLine(to: CGPoint(x: 9.5, y: 0.5)); p.addLine(to: CGPoint(x: 9.5, y: 7.5))
            p.addLine(to: CGPoint(x: 7.5, y: 7.5))
        case .close:
            p.move(to: .zero); p.addLine(to: CGPoint(x: 10, y: 10))
            p.move(to: CGPoint(x: 10, y: 0)); p.addLine(to: CGPoint(x: 0, y: 10))
        }
        return p
    }
}

/// Zona de arrastre: mueve la ventana y maximiza con doble clic, como Windows.
struct WindowDragArea: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { DragView() }
    func updateNSView(_ nsView: NSView, context: Context) {}

    final class DragView: NSView {
        override var mouseDownCanMoveWindow: Bool { false }
        override func mouseDown(with event: NSEvent) {
            if event.clickCount == 2 {
                window?.zoom(nil)
            } else {
                window?.performDrag(with: event)
            }
        }
    }
}
