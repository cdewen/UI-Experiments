import SwiftUI

struct CharcoalScribbleDemo: View {
    @State private var isStruck = false

    var body: some View {
        VStack(alignment: .leading, spacing: 32) {
            ScribbleSample(
                text: "Finish the design review",
                variant: .squiggle,
                isStruck: isStruck
            )
            ScribbleSample(
                text: "Buy fresh coffee",
                variant: .cross,
                isStruck: isStruck
            )
            ScribbleSample(
                text: "Send the project update",
                variant: .hatch,
                isStruck: isStruck
            )

            Button(isStruck ? "Clear scribbles" : "Scribble text") {
                isStruck.toggle()
            }
            .buttonStyle(.borderedProminent)
        }
        .padding()
        .fontDesign(.rounded)
        .foregroundStyle(.primary)
        .background(.background)
    }
}

private struct ScribbleSample: View {
    let text: String
    let variant: ScribbleVariant
    let isStruck: Bool

    var body: some View {
        Text(text)
            .font(.title2.bold())
            .demoScribble(variant: variant, isActive: isStruck)
    }
}

private extension View {
    func demoScribble(variant: ScribbleVariant, isActive: Bool) -> some View {
        overlay {
            GeometryReader { proxy in
                ScribblePath(variant: variant)
                    .trim(from: 0, to: isActive ? 1 : 0)
                    .stroke(
                        .primary,
                        style: .init(lineWidth: 3, lineCap: .round, lineJoin: .round)
                    )
            }
            .allowsHitTesting(false)
        }
        .animation(.easeInOut(duration: 0.4), value: isActive)
    }
}

private enum ScribbleVariant {
    case squiggle
    case cross
    case hatch
}

private struct ScribblePath: Shape {
    let variant: ScribbleVariant

    func path(in rect: CGRect) -> Path {
        switch variant {
        case .squiggle:
            squiggle(in: rect)
        case .cross:
            cross(in: rect)
        case .hatch:
            hatch(in: rect)
        }
    }

    private func squiggle(in rect: CGRect) -> Path {
        var path = Path()
        let inset: CGFloat = 3
        let width = max(rect.width - inset * 2, 0)
        let y = rect.midY

        path.move(to: CGPoint(x: inset, y: y + 5))
        path.addCurve(
            to: CGPoint(x: inset + width * 0.14, y: y - 8),
            control1: CGPoint(x: inset + width * 0.05, y: y + 1),
            control2: CGPoint(x: inset + width * 0.12, y: y - 8)
        )
        path.addCurve(
            to: CGPoint(x: inset + width * 0.30, y: y + 5),
            control1: CGPoint(x: inset + width * 0.18, y: y - 8),
            control2: CGPoint(x: inset + width * 0.25, y: y + 5)
        )
        path.addCurve(
            to: CGPoint(x: inset + width * 0.43, y: y - 8),
            control1: CGPoint(x: inset + width * 0.34, y: y + 5),
            control2: CGPoint(x: inset + width * 0.38, y: y - 8)
        )
        path.addCurve(
            to: CGPoint(x: inset + width * 0.56, y: y + 4),
            control1: CGPoint(x: inset + width * 0.48, y: y - 8),
            control2: CGPoint(x: inset + width * 0.52, y: y + 2)
        )
        path.addCurve(
            to: CGPoint(x: inset + width * 0.67, y: y - 4),
            control1: CGPoint(x: inset + width * 0.59, y: y + 2),
            control2: CGPoint(x: inset + width * 0.63, y: y - 4)
        )
        path.addCurve(
            to: CGPoint(x: inset + width, y: y + 1),
            control1: CGPoint(x: inset + width * 0.76, y: y + 1),
            control2: CGPoint(x: inset + width * 0.92, y: y)
        )
        return path
    }

    private func cross(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + 3, y: rect.minY + 3))
        path.addLine(to: CGPoint(x: rect.maxX - 3, y: rect.maxY - 3))
        path.move(to: CGPoint(x: rect.minX + 8, y: rect.maxY - 4))
        path.addLine(to: CGPoint(x: rect.maxX - 3, y: rect.minY + 2))
        return path
    }

    private func hatch(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + 3, y: rect.minY + 4))
        path.addLine(to: CGPoint(x: rect.maxX - 3, y: rect.minY + 2))
        path.addLine(to: CGPoint(x: rect.minX + 7, y: rect.maxY - 7))
        path.addLine(to: CGPoint(x: rect.maxX - 3, y: rect.maxY - 3))
        return path
    }
}

#Preview {
    NavigationStack {
        CharcoalScribbleDemo()
            .navigationTitle("Charcoal Scribble")
    }
}
