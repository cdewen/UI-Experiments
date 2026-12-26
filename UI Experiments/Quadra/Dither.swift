import Foundation

enum Quadrant: Int, CaseIterable {
    case topLeft, topRight, bottomRight, bottomLeft
}

/// The dithered balance rectangle, ported from the design's `Quadrant` component.
/// Each quadrant fills outward from the center; an 8×8 Bayer matrix turns density into dots.
struct Dither {
    static let cellsAcross = 140

    /// Origins of the dots to draw, in points.
    var lit: [[CGPoint]] = Array(repeating: [], count: 4)
    var empty: [CGPoint] = []
    let dotSize: Double

    /// - Parameters:
    ///   - values: completion (0–1) per quadrant, in `Quadrant` order.
    ///   - entrance: 0–1, scales how far every quadrant reaches.
    init(values: [Double], entrance: Double, size: CGSize) {
        let width = Double(size.width), height = Double(size.height)
        let cell = width / Double(Self.cellsAcross)
        dotSize = max(0.75, cell * 0.75)
        guard width > 0, height > 0 else { return }

        let columns = Self.cellsAcross
        let rows = Int((height / cell).rounded())
        guard rows > 0 else { return }
        let rowHeight = height / Double(rows)
        let halfColumns = Double(columns) / 2, halfRows = Double(rows) / 2

        let shapes = values.map(Self.shapeExponent)
        let gradients = values.map(Self.gradientExponent)
        let reaches = zip(values, shapes).map { Self.reach($0 * entrance, shape: $1) }

        for row in 0..<rows {
            let y = (Double(row) + 0.5 - halfRows) / halfRows
            if abs(y) < 1 / halfRows { continue } // keep the cross between quadrants clear

            for column in 0..<columns {
                let x = (Double(column) + 0.5 - halfColumns) / halfColumns
                if abs(x) < 1 / halfColumns { continue }

                let quadrant: Quadrant = y < 0
                    ? (x < 0 ? .topLeft : .topRight)
                    : (x < 0 ? .bottomLeft : .bottomRight)
                let q = quadrant.rawValue
                let shape = shapes[q], reach = reaches[q]
                let distance = pow(pow(abs(x), shape) + pow(abs(y), shape), 1 / shape)

                let origin = CGPoint(
                    x: Double(column) * cell + (cell - dotSize) / 2,
                    y: Double(row) * rowHeight + (rowHeight - dotSize) / 2
                )

                if distance <= reach, reach > 0 {
                    let density = 0.04 + 0.96 * pow(max(0, 1 - distance / reach), gradients[q])
                    if density > (Self.bayer[row % 8][column % 8] + 0.5) / 64 {
                        lit[q].append(origin)
                        continue
                    }
                }
                if row.isMultiple(of: 2), column.isMultiple(of: 2) { empty.append(origin) }
            }
        }
    }

    // MARK: Shape

    /// Superellipse exponent: 2 is round, higher is squarer.
    static func shapeExponent(_ value: Double) -> Double {
        let roundness = (25 + 50 * value.limited(to: 0...1)) / 100
        return 2 + pow(1 - roundness, 2) * 14
    }

    /// How far the fill extends (1 = edge, 2^(1/shape) = far corner).
    static func reach(_ value: Double, shape: Double) -> Double {
        guard value > 0.004 else { return 0 }
        return 0.05 + reachCurve.value(at: value) * (pow(2, 1 / shape) - 0.04)
    }

    /// Chosen so density is 50% at the midpoint curve's distance.
    static func gradientExponent(_ value: Double) -> Double {
        let midpoint = 0.5 + 0.5 * midpointCurve.value(at: value)
        return log(0.5) / log((1 - midpoint).limited(to: 0.05...0.95))
    }

    private static let midpointCurve = CubicBezier(x1: 0.57, y1: 0, x2: 0.54, y2: 0.9)
    private static let reachCurve = CubicBezier(x1: 0.03, y1: 0.48, x2: 0.8, y2: 0.59)

    static let bayer: [[Double]] = {
        var matrix: [[Double]] = [[0]]
        while matrix.count < 8 {
            let n = matrix.count
            let offsets: [[Double]] = [[0, 2], [3, 1]]
            matrix = (0..<n * 2).map { y in
                (0..<n * 2).map { x in 4 * matrix[y % n][x % n] + offsets[y / n][x / n] }
            }
        }
        return matrix
    }()
}

/// CSS-style cubic-bezier easing.
struct CubicBezier {
    let x1, y1, x2, y2: Double

    func value(at progress: Double) -> Double {
        if progress <= 0 { return 0 }
        if progress >= 1 { return 1 }
        var low = 0.0, high = 1.0, t = progress
        for _ in 0..<28 {
            t = (low + high) / 2
            if Self.component(t, x1, x2) < progress { low = t } else { high = t }
        }
        return Self.component(t, y1, y2).limited(to: 0...1)
    }

    private static func component(_ t: Double, _ a: Double, _ b: Double) -> Double {
        let u = 1 - t
        return 3 * u * u * t * a + 3 * u * t * t * b + t * t * t
    }
}

extension Comparable {
    func limited(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
