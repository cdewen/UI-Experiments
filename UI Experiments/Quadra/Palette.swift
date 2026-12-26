import Foundation

/// sRGB, 0–1 per channel.
struct RGB {
    var red, green, blue: Double

    /// The glow color: CSS `brightness(1.4) saturate(1.4)`.
    var bloom: RGB {
        let r = min(1, red * 1.4), g = min(1, green * 1.4), b = min(1, blue * 1.4)
        let gray = 0.213 * r + 0.715 * g + 0.072 * b
        func saturate(_ channel: Double) -> Double { (gray + (channel - gray) * 1.4).limited(to: 0...1) }
        return RGB(red: saturate(r), green: saturate(g), blue: saturate(b))
    }
}

/// Four colors from one hue: evenly spaced OKLCH lightness steps, each at 85% of the
/// most vivid chroma sRGB can show at that lightness.
enum Palette {
    private static let lightness = [0.32, 0.48, 0.64, 0.80] // `Quadrant` order
    private static let vividness = 0.85

    static func colors(hue: Double) -> [RGB] {
        lightness.map { l in
            let linear = oklchToLinear(l, vividness * maxChroma(l, hue), hue).map(encode)
            return RGB(red: linear[0], green: linear[1], blue: linear[2])
        }
    }

    /// Interpolates the short way round the color wheel.
    static func hue(from: Double, to: Double, progress: Double) -> Double {
        let delta = (to - from + 540).truncatingRemainder(dividingBy: 360) - 180
        return (from + delta * progress + 360).truncatingRemainder(dividingBy: 360)
    }

    private static func maxChroma(_ l: Double, _ hue: Double) -> Double {
        var low = 0.0, high = 0.4
        for _ in 0..<24 {
            let middle = (low + high) / 2
            let fits = oklchToLinear(l, middle, hue).allSatisfy { $0 >= -1e-4 && $0 <= 1 + 1e-4 }
            if fits { low = middle } else { high = middle }
        }
        return low
    }

    private static func oklchToLinear(_ lightness: Double, _ chroma: Double, _ hue: Double) -> [Double] {
        let a = chroma * cos(hue * .pi / 180), b = chroma * sin(hue * .pi / 180)
        let l = pow(lightness + 0.3963377774 * a + 0.2158037573 * b, 3)
        let m = pow(lightness - 0.1055613458 * a - 0.0638541728 * b, 3)
        let s = pow(lightness - 0.0894841775 * a - 1.2914855480 * b, 3)
        let red = 4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s
        let green = -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s
        let blue = -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s
        return [red, green, blue]
    }

    private static func encode(_ linear: Double) -> Double {
        let v = linear.limited(to: 0...1)
        return v <= 0.0031308 ? 12.92 * v : 1.055 * pow(v, 1 / 2.4) - 0.055
    }
}
