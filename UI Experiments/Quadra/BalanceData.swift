import Foundation

struct BalanceCategory {
    let name: String
    let done: Int
    let parts: Int

    var percent: Int { Int((Double(done) / Double(parts) * 100).rounded()) }
    var completion: Double { Double(percent) / 100 }
}

/// One tab: a hue and four categories, one per quadrant.
struct BalanceSet {
    let title: String
    let hue: Double
    let topLeft: BalanceCategory
    let topRight: BalanceCategory
    let bottomRight: BalanceCategory
    let bottomLeft: BalanceCategory

    /// In `Quadrant` order.
    var categories: [BalanceCategory] { [topLeft, topRight, bottomRight, bottomLeft] }

    var summary: String {
        "\(title) balance: " + categories.map { "\($0.name) \($0.percent)%" }.joined(separator: ", ")
    }

    // Sample data from the design.
    static let workout = BalanceSet(
        title: "Workout",
        hue: 262,
        topLeft: BalanceCategory(name: "Strength", done: 5, parts: 5),
        topRight: BalanceCategory(name: "HIIT", done: 2, parts: 4),
        bottomRight: BalanceCategory(name: "Endurance", done: 2, parts: 3),
        bottomLeft: BalanceCategory(name: "Mobility", done: 1, parts: 6)
    )

    static let diet = BalanceSet(
        title: "Diet",
        hue: 150,
        topLeft: BalanceCategory(name: "Protein", done: 3, parts: 5),
        topRight: BalanceCategory(name: "Carbs", done: 4, parts: 4),
        bottomRight: BalanceCategory(name: "Fat", done: 1, parts: 3),
        bottomLeft: BalanceCategory(name: "Fiber", done: 2, parts: 5)
    )
}
