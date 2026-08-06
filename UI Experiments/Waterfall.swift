//
//  Waterfall.swift
//  UI Experiments
//
//  Created by Carter Ewen on 8/6/26.
//

import SwiftUI

// MARK: - Item requirement

/// A grid item whose proportions are known without rendering it.
public protocol MasonryItem: Identifiable {
    /// width ÷ height. A 1200×1600 portrait photo is 0.75; a 16:9 still is 1.777.
    /// If your source genuinely doesn't provide dimensions, return a sensible
    /// constant — a wrong-but-stable height is far better than a correct-but-late one.
    var aspectRatio: CGFloat { get }
}

// MARK: - Column assignment strategy

public enum MasonryAssignment {
    /// Greedy shortest-column-first. Bottoms stay level; visual order is only
    /// approximately reading order. This is what Pinterest does.
    case balanced
    /// Strict left-to-right reading order. Column bottoms can diverge badly with
    /// unevenly-proportioned content. Use when order carries meaning (rankings, dates).
    case roundRobin
}

// MARK: - Positioner

/// Assigns items to columns and computes exact heights. Append-only by design.
///
/// Never re-run assignment over items that are already placed. Re-balancing moves
/// an item from column 1 to column 3 while the user is looking at it, which reads
/// as content teleporting. Web libraries make the same guarantee — masonic's
/// position cache is only ever appended to or thrown away wholesale.
public struct MasonryPositioner<Item: MasonryItem> {

    public let columnCount: Int
    public let columnWidth: CGFloat
    public let verticalSpacing: CGFloat
    public let assignment: MasonryAssignment

    public private(set) var columns: [[Item]]
    public private(set) var columnHeights: [CGFloat]

    private var placedCount: Int = 0

    public init(
        columnCount: Int,
        columnWidth: CGFloat,
        verticalSpacing: CGFloat,
        assignment: MasonryAssignment = .balanced
    ) {
        precondition(columnCount > 0, "columnCount must be at least 1")
        self.columnCount = columnCount
        self.columnWidth = columnWidth
        self.verticalSpacing = verticalSpacing
        self.assignment = assignment
        self.columns = Array(repeating: [], count: columnCount)
        self.columnHeights = Array(repeating: 0, count: columnCount)
    }

    /// The height of the tallest column — i.e. the true content height of the grid.
    public var contentHeight: CGFloat { columnHeights.max() ?? 0 }

    /// Rounded to whole points so that a column's stated height always equals the
    /// sum of what SwiftUI actually lays out. Subpixel drift over a few hundred
    /// items is enough to produce a visible gap at the bottom.
    public func height(for item: Item) -> CGFloat {
        let ratio = item.aspectRatio.isFinite && item.aspectRatio > 0 ? item.aspectRatio : 1
        return (columnWidth / ratio).rounded()
    }

    public mutating func append<S: Sequence>(contentsOf newItems: S) where S.Element == Item {
        for item in newItems {
            let target: Int
            switch assignment {
            case .balanced:  target = shortestColumnIndex()
            case .roundRobin: target = placedCount % columnCount
            }
            let h = height(for: item)
            columns[target].append(item)
            columnHeights[target] += columnHeights[target] == 0 ? h : h + verticalSpacing
            placedCount += 1
        }
    }

    private func shortestColumnIndex() -> Int {
        var best = 0
        for i in 1..<columnCount where columnHeights[i] < columnHeights[best] - 0.5 {
            best = i
        }
        return best
    }
}

// MARK: - The grid

public struct LazyMasonryGrid<Item: MasonryItem, Content: View>: View {

    private let items: [Item]
    private let columnCount: Int
    private let horizontalSpacing: CGFloat
    private let verticalSpacing: CGFloat
    private let assignment: MasonryAssignment
    private let pinsContentHeight: Bool
    private let content: (Item) -> Content

    @State private var positioner: MasonryPositioner<Item>?
    @State private var placedCount: Int = 0
    @State private var measuredWidth: CGFloat = 0

    /// - Parameters:
    ///   - pinsContentHeight: pins the grid to its exact computed height rather than
    ///     letting the lazy stacks estimate it. This is what removes scroll-indicator
    ///     drift and makes `scrollTo` land accurately, and it's safe *only* because
    ///     every cell height here is imposed rather than measured. If you ever see
    ///     clipping at the bottom, your arithmetic and SwiftUI's disagree — turn this
    ///     off and find the discrepancy before turning it back on.
    public init(
        items: [Item],
        columns: Int = 3,
        horizontalSpacing: CGFloat = 8,
        verticalSpacing: CGFloat = 8,
        assignment: MasonryAssignment = .balanced,
        pinsContentHeight: Bool = true,
        @ViewBuilder content: @escaping (Item) -> Content
    ) {
        self.items = items
        self.columnCount = max(1, columns)
        self.horizontalSpacing = horizontalSpacing
        self.verticalSpacing = verticalSpacing
        self.assignment = assignment
        self.pinsContentHeight = pinsContentHeight
        self.content = content
    }

    public var body: some View {
        // One geometry read, at the container. This is fine — it's the *per-item*
        // measurement that breaks lazy layout, not measuring the viewport once.
        GeometryReader { proxy in
            ScrollView {
                grid
            }
            .scrollIndicators(.hidden)
            .onAppear { rebuild(width: proxy.size.width) }
            .onChange(of: proxy.size.width) { _, new in rebuild(width: new) }
            .onChange(of: columnCount) { _, _ in rebuild(width: measuredWidth) }
            .onChange(of: items.count) { _, _ in integrateNewItems() }
        }
    }

    @ViewBuilder
    private var grid: some View {
        if let positioner {
            HStack(alignment: .top, spacing: horizontalSpacing) {
                ForEach(0..<positioner.columnCount, id: \.self) { index in
                    LazyVStack(spacing: verticalSpacing) {
                        ForEach(positioner.columns[index]) { item in
                            content(item)
                                .frame(
                                    width: positioner.columnWidth,
                                    height: positioner.height(for: item)
                                )
                                .clipped()
                        }
                    }
                    .frame(width: positioner.columnWidth)
                }
            }
            .frame(
                height: pinsContentHeight ? positioner.contentHeight : nil,
                alignment: .top
            )
        } else {
            Color.clear
        }
    }

    // MARK: Layout lifecycle

    private func columnWidth(for totalWidth: CGFloat) -> CGFloat {
        let gutters = horizontalSpacing * CGFloat(columnCount - 1)
        return ((totalWidth - gutters) / CGFloat(columnCount)).rounded(.down)
    }

    /// Full rebuild. Only for events that invalidate every position — rotation,
    /// column-count change, or a wholesale data replacement.
    private func rebuild(width: CGFloat) {
        guard width > 0 else { return }
        measuredWidth = width
        var p = MasonryPositioner<Item>(
            columnCount: columnCount,
            columnWidth: columnWidth(for: width),
            verticalSpacing: verticalSpacing,
            assignment: assignment
        )
        p.append(contentsOf: items)
        positioner = p
        placedCount = items.count
    }

    /// Incremental append for pagination. O(new items), and crucially it leaves
    /// every already-visible item exactly where it was.
    private func integrateNewItems() {
        guard var p = positioner else {
            rebuild(width: measuredWidth)
            return
        }
        // Shrinking or reordering means the tail no longer matches — start over.
        guard items.count > placedCount else {
            rebuild(width: measuredWidth)
            return
        }
        p.append(contentsOf: items[placedCount...])
        positioner = p
        placedCount = items.count
    }
}

// MARK: - Preview

private struct PreviewPhoto: MasonryItem {
    let id: Int
    let pixelWidth: CGFloat
    let pixelHeight: CGFloat
    let hue: Double

    var aspectRatio: CGFloat { pixelWidth / pixelHeight }
}

private struct MasonryPreview: View {
    private let photos: [PreviewPhoto] = (0..<60).map { seed in
        let heights: [CGFloat] = [600, 800, 1000, 1200, 1400]
        return PreviewPhoto(
            id: seed,
            pixelWidth: 800,
            pixelHeight: heights[seed % heights.count],
            hue: Double(seed % 12) / 12
        )
    }

    var body: some View {
        LazyMasonryGrid(
            items: photos,
            columns: 3,
            horizontalSpacing: 8,
            verticalSpacing: 8
        ) { photo in
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(hue: photo.hue, saturation: 0.5, brightness: 0.85))
                .overlay {
                    Text("\(photo.id)")
                        .font(.caption)
                        .foregroundStyle(.white)
                }
                .onAppear {
                    print("[Masonry Preview] rendered rectangle \(photo.id)")
                }
                .onDisappear {
                    print("[Masonry Preview] unrendered rectangle \(photo.id)")
                }
        }
        .padding(.horizontal, 16)
    }
}

#Preview("Colored Rectangles") {
    MasonryPreview()
}
