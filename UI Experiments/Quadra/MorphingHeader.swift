import CoreText
import SwiftUI
import UIKit

/// Centered tab titles whose weight, letter spacing and color blend with `progress`
/// (0 = first tab, 1 = second), so they can follow a finger or an animation.
struct MorphingHeader: View, Animatable {
    let titles: [String]
    let selection: Int
    var progress: Double
    let onSelect: (Int) -> Void

    @ScaledMetric(relativeTo: .title2) private var fontSize = 24.0

    private let activeTracking = 2.5
    private let inactiveGray = 0.5

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        HStack(spacing: 10) {
            ForEach(titles.indices, id: \.self) { index in
                let emphasis = (1 - abs(progress - Double(index))).limited(to: 0...1)

                Button {
                    onSelect(index)
                } label: {
                    Text(titles[index])
                        .font(VariableSerif.font(size: fontSize, emphasis: emphasis))
                        .tracking(activeTracking * emphasis)
                        .foregroundStyle(Color(white: inactiveGray * (1 - emphasis)))
                        .lineLimit(1)
                        .fixedSize()
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(index == selection ? .isSelected : [])
            }
        }
        .frame(maxWidth: .infinity)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}

/// New York at any weight between regular and heavy, using the font's weight axis.
private enum VariableSerif {
    private static let weightAxis = 0x77676874 // 'wght'

    static func font(size: Double, emphasis: Double) -> Font {
        guard let range = weightRange else {
            // No weight axis: step through the named weights instead.
            let steps: [Font.Weight] = [.regular, .medium, .semibold, .bold, .heavy, .black]
            let step = Int((emphasis * Double(steps.count - 1)).rounded())
            return .system(size: size, weight: steps[step], design: .serif)
        }
        let weight = (400 + 500 * emphasis).limited(to: range)
        let variation = UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String)
        let descriptor = regularDescriptor.addingAttributes([
            variation: [NSNumber(value: weightAxis): NSNumber(value: weight)]
        ])
        return Font(UIFont(descriptor: descriptor, size: size) as CTFont)
    }

    private static let regularDescriptor: UIFontDescriptor = {
        let descriptor = UIFont.systemFont(ofSize: 24).fontDescriptor
        return descriptor.withDesign(.serif) ?? descriptor
    }()

    private static let weightRange: ClosedRange<Double>? = {
        let font = UIFont(descriptor: regularDescriptor, size: 24) as CTFont
        guard let axes = CTFontCopyVariationAxes(font) as? [[String: Any]],
              let axis = axes.first(where: {
                  ($0[kCTFontVariationAxisIdentifierKey as String] as? NSNumber)?.intValue == weightAxis
              }),
              let low = (axis[kCTFontVariationAxisMinimumValueKey as String] as? NSNumber)?.doubleValue,
              let high = (axis[kCTFontVariationAxisMaximumValueKey as String] as? NSNumber)?.doubleValue,
              low < high
        else { return nil }
        return low...high
    }()
}
