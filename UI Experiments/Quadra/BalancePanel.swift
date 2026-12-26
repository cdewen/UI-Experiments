import CoreText
import SwiftUI

/// The dithered rectangle with a stat at each corner. `progress` blends from the first
/// set to the second; `entrance` grows the fill from nothing.
struct BalancePanel: View, Animatable {
    let from: BalanceSet
    let to: BalanceSet
    var progress: Double
    var entrance: Double

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(progress, entrance) }
        set {
            progress = newValue.first
            entrance = newValue.second
        }
    }

    private var visibleSet: BalanceSet { progress < 0.5 ? from : to }

    /// Labels fade out, swap at the halfway point, then fade back in.
    private var labelOpacity: Double { min(1, abs(progress - 0.5) * 4) }

    var body: some View {
        VStack(spacing: 10) {
            HStack(alignment: .bottom) {
                CornerStat(category: visibleSet.topLeft, alignment: .leading, isNumberFirst: true)
                Spacer()
                CornerStat(category: visibleSet.topRight, alignment: .trailing, isNumberFirst: true)
            }
            .opacity(labelOpacity)

            Canvas { context, size in
                draw(in: context, size: size)
            }
            .aspectRatio(350 / 199, contentMode: .fit)

            HStack(alignment: .top) {
                CornerStat(category: visibleSet.bottomLeft, alignment: .leading, isNumberFirst: false)
                Spacer()
                CornerStat(category: visibleSet.bottomRight, alignment: .trailing, isNumberFirst: false)
            }
            .opacity(labelOpacity)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(visibleSet.summary)
    }

    private func draw(in context: GraphicsContext, size: CGSize) {
        let values = zip(from.categories, to.categories).map { start, end in
            start.completion + (end.completion - start.completion) * progress
        }
        let easedEntrance = 1 - pow(1 - entrance, 3)
        let dither = Dither(values: values, entrance: easedEntrance, size: size)
        let colors = Palette.colors(hue: Palette.hue(from: from.hue, to: to.hue, progress: progress))

        func path(_ origins: [CGPoint]) -> Path {
            let dot = CGSize(width: dither.dotSize, height: dither.dotSize)
            return Path { $0.addRects(origins.map { CGRect(origin: $0, size: dot) }) }
        }
        let litPaths = dither.lit.map(path)

        context.fill(path(dither.empty), with: .color(Color(red: 227 / 255, green: 231 / 255, blue: 237 / 255)))

        // Glow: a blurred, brighter copy under the lit dots.
        var glow = context
        glow.opacity = 0.75
        glow.addFilter(.blur(radius: 8 * size.width / 350))
        glow.drawLayer { layer in
            for (dots, color) in zip(litPaths, colors) {
                layer.fill(dots, with: .color(Color(color.bloom)))
            }
        }

        for (dots, color) in zip(litPaths, colors) {
            context.fill(dots, with: .color(Color(color)))
        }
    }
}

private struct CornerStat: View {
    let category: BalanceCategory
    let alignment: HorizontalAlignment
    let isNumberFirst: Bool

    var body: some View {
        VStack(alignment: alignment, spacing: 4) {
            if isNumberFirst { number }
            Text(category.name)
                .font(.system(size: 11.5, weight: .semibold))
                .tracking(1.15)
                .textCase(.uppercase)
                .foregroundStyle(Color(white: 112 / 255))
            if !isNumberFirst { number }
        }
    }

    /// Registers the bundled font on first use, so no Info.plist entry is needed.
    private static let numberFont: Font = {
        if let url = Bundle.main.url(forResource: "BarlowCondensed-ExtraBold", withExtension: "ttf") {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
        return .custom("BarlowCondensed-ExtraBold", fixedSize: 30)
    }()

    private var number: some View {
        Text(verbatim: "\(category.percent)")
            .font(Self.numberFont)
            .monospacedDigit()
            .foregroundStyle(Color(white: 17 / 255))
            .frame(height: 30)
    }
}

private extension Color {
    init(_ rgb: RGB) {
        self.init(.sRGB, red: rgb.red, green: rgb.green, blue: rgb.blue)
    }
}
