//
//  Waterfall.swift
//  UI Experiments
//
//  Created by Carter Ewen on 8/6/26.
//

import SwiftUI
import UIKit

// MARK: - Item requirement

/// A grid item whose proportions are known without rendering it.
public protocol MasonryItem: Identifiable {
    /// width ÷ height. A 1200×1600 portrait photo is 0.75; a 16:9 still is 1.777.
    /// If your source genuinely doesn't provide dimensions, return a sensible
    /// constant — a wrong-but-stable height is far better than a correct-but-late one.
    var aspectRatio: CGFloat { get }
}

// MARK: - Column assignment strategy

public enum MasonryAssignment: Equatable {
    /// Greedy shortest-column-first. Bottoms stay level; visual order is only
    /// approximately reading order. This is what Pinterest does.
    case balanced
    /// Strict left-to-right reading order. Column bottoms can diverge badly with
    /// unevenly-proportioned content. Use when order carries meaning (rankings, dates).
    case roundRobin
}

// MARK: - The grid

public struct LazyMasonryGrid<Item: MasonryItem, Content: View>: View {

    private let items: [Item]
    private let options: MasonryLayoutOptions
    private let renderingOverscan: CGFloat
    private let content: (Item) -> Content

    /// - Parameters:
    ///   - renderingOverscan: Number of viewport heights kept rendered above and below
    ///     the visible area. Increase this to trade memory for less cell lifecycle churn.
    public init(
        items: [Item],
        columns: Int = 3,
        horizontalSpacing: CGFloat = 8,
        verticalSpacing: CGFloat = 8,
        assignment: MasonryAssignment = .balanced,
        renderingOverscan: CGFloat = 1,
        @ViewBuilder content: @escaping (Item) -> Content
    ) {
        self.items = items
        self.options = MasonryLayoutOptions(
            columnCount: max(1, columns),
            horizontalSpacing: max(0, horizontalSpacing),
            verticalSpacing: max(0, verticalSpacing),
            assignment: assignment
        )
        self.renderingOverscan = max(0, renderingOverscan)
        self.content = content
    }

    public var body: some View {
        MasonryCollectionView(
            items: items,
            options: options,
            renderingOverscan: renderingOverscan,
            content: content
        )
    }
}

private struct MasonryLayoutOptions: Equatable {
    let columnCount: Int
    let horizontalSpacing: CGFloat
    let verticalSpacing: CGFloat
    let assignment: MasonryAssignment
}

private struct MasonrySnapshot<ID: Hashable>: Equatable {
    let itemIDs: [ID]
    let aspectRatios: [CGFloat]
    let options: MasonryLayoutOptions
}

// MARK: - Virtualized UIKit bridge

/// SwiftUI's `LazyVStack` estimates the off-screen height of its children. Three
/// independent stacks therefore acquire three different estimates in a tall grid,
/// even when every cell has an explicit frame. UICollectionView accepts all of the
/// exact frames up front while still creating only the visible cells.
private struct MasonryCollectionView<Item: MasonryItem, Content: View>: UIViewRepresentable {
    let items: [Item]
    let options: MasonryLayoutOptions
    let renderingOverscan: CGFloat
    let content: (Item) -> Content

    private var snapshot: MasonrySnapshot<Item.ID> {
        MasonrySnapshot(
            itemIDs: items.map(\.id),
            aspectRatios: items.map { item in
                let ratio = item.aspectRatio
                return ratio.isFinite && ratio > 0 ? ratio : 1
            },
            options: options
        )
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(items: items, content: content, snapshot: snapshot)
    }

    func makeUIView(context: Context) -> MasonryCollectionContainer {
        let layout = MasonryCollectionLayout()
        layout.update(aspectRatios: snapshot.aspectRatios, options: options)

        let collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collectionView.backgroundColor = .clear
        collectionView.showsVerticalScrollIndicator = false
        collectionView.contentInsetAdjustmentBehavior = .never
        collectionView.dataSource = context.coordinator
        collectionView.register(
            UICollectionViewCell.self,
            forCellWithReuseIdentifier: Coordinator.reuseIdentifier
        )
        let container = MasonryCollectionContainer(collectionView: collectionView)
        container.renderingOverscan = renderingOverscan
        return container
    }

    func updateUIView(_ container: MasonryCollectionContainer, context: Context) {
        let collectionView = container.collectionView
        let coordinator = context.coordinator
        let oldSnapshot = coordinator.snapshot
        let newSnapshot = snapshot
        let dataChanged = newSnapshot.itemIDs != oldSnapshot.itemIDs
        let layoutChanged = newSnapshot.aspectRatios != oldSnapshot.aspectRatios
            || newSnapshot.options != oldSnapshot.options
        let isAppend = newSnapshot.itemIDs.count > oldSnapshot.itemIDs.count
            && newSnapshot.itemIDs.starts(with: oldSnapshot.itemIDs)

        coordinator.update(items: items, content: content, snapshot: newSnapshot)
        container.renderingOverscan = renderingOverscan

        if layoutChanged {
            let layout = collectionView.collectionViewLayout as! MasonryCollectionLayout
            layout.update(aspectRatios: newSnapshot.aspectRatios, options: options)
            layout.invalidateLayout()
        }
        if dataChanged {
            if isAppend {
                collectionView.insertItems(at: (oldSnapshot.itemIDs.count..<items.count).map {
                    IndexPath(item: $0, section: 0)
                })
            } else {
                collectionView.reloadData()
            }
        }
    }

    final class Coordinator: NSObject, UICollectionViewDataSource {
        static var reuseIdentifier: String { "MasonryCell" }

        private var items: [Item]
        private var content: (Item) -> Content
        fileprivate var snapshot: MasonrySnapshot<Item.ID>

        init(
            items: [Item],
            content: @escaping (Item) -> Content,
            snapshot: MasonrySnapshot<Item.ID>
        ) {
            self.items = items
            self.content = content
            self.snapshot = snapshot
        }

        fileprivate func update(
            items: [Item],
            content: @escaping (Item) -> Content,
            snapshot: MasonrySnapshot<Item.ID>
        ) {
            self.items = items
            self.content = content
            self.snapshot = snapshot
        }

        func collectionView(
            _ collectionView: UICollectionView,
            numberOfItemsInSection section: Int
        ) -> Int {
            items.count
        }

        func collectionView(
            _ collectionView: UICollectionView,
            cellForItemAt indexPath: IndexPath
        ) -> UICollectionViewCell {
            let cell = collectionView.dequeueReusableCell(
                withReuseIdentifier: Self.reuseIdentifier,
                for: indexPath
            )
            cell.backgroundColor = .clear
            cell.clipsToBounds = true
            cell.contentConfiguration = UIHostingConfiguration {
                content(items[indexPath.item])
            }
            .margins(.all, 0)
            return cell
        }
    }
}

/// Makes the collection's real viewport larger than the visible SwiftUI view.
/// UICollectionView only retains cells that intersect its bounds, so returning
/// extra layout attributes alone is not sufficient to implement overscan.
private final class MasonryCollectionContainer: UIView {
    let collectionView: UICollectionView

    var renderingOverscan: CGFloat = 0 {
        didSet {
            guard renderingOverscan != oldValue else { return }
            setNeedsLayout()
        }
    }

    private var currentBuffer: CGFloat = 0

    init(collectionView: UICollectionView) {
        self.collectionView = collectionView
        super.init(frame: .zero)
        backgroundColor = .clear
        clipsToBounds = false
        addSubview(collectionView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let newBuffer = bounds.height * renderingOverscan
        let logicalOffset = collectionView.contentOffset.y + currentBuffer
        collectionView.frame = bounds.insetBy(dx: 0, dy: -newBuffer)

        guard newBuffer != currentBuffer else { return }
        collectionView.contentInset = UIEdgeInsets(
            top: newBuffer,
            left: 0,
            bottom: newBuffer,
            right: 0
        )
        collectionView.contentOffset.y = logicalOffset - newBuffer
        currentBuffer = newBuffer
    }
}

private final class MasonryCollectionLayout: UICollectionViewLayout {
    private var aspectRatios: [CGFloat] = []
    private var options = MasonryLayoutOptions(
        columnCount: 1,
        horizontalSpacing: 0,
        verticalSpacing: 0,
        assignment: .balanced
    )

    private var attributesByItem: [UICollectionViewLayoutAttributes] = []
    private var attributesByMinY: [UICollectionViewLayoutAttributes] = []
    private var contentSize: CGSize = .zero
    private var maximumItemHeight: CGFloat = 0
    private var preparedWidth: CGFloat = -1

    func update(aspectRatios: [CGFloat], options: MasonryLayoutOptions) {
        self.aspectRatios = aspectRatios
        self.options = options
        preparedWidth = -1
    }

    override func prepare() {
        super.prepare()
        guard let collectionView else { return }
        let width = collectionView.bounds.width
        guard width > 0, width != preparedWidth else { return }

        let gutters = options.horizontalSpacing * CGFloat(options.columnCount - 1)
        let columnWidth = max(
            0,
            ((width - gutters) / CGFloat(options.columnCount)).rounded(.down)
        )
        let usedWidth = columnWidth * CGFloat(options.columnCount) + gutters
        let leadingInset = ((width - usedWidth) / 2).rounded(.down)
        var columnHeights = Array(repeating: CGFloat.zero, count: options.columnCount)

        attributesByItem = aspectRatios.enumerated().map { index, aspectRatio in
            let column = columnIndex(for: index, heights: columnHeights)
            let height = (columnWidth / aspectRatio).rounded()
            let y = columnHeights[column] == 0
                ? 0
                : columnHeights[column] + options.verticalSpacing
            let attributes = UICollectionViewLayoutAttributes(
                forCellWith: IndexPath(item: index, section: 0)
            )
            attributes.frame = CGRect(
                x: leadingInset + CGFloat(column) * (columnWidth + options.horizontalSpacing),
                y: y,
                width: columnWidth,
                height: height
            )
            columnHeights[column] = y + height
            return attributes
        }
        attributesByMinY = attributesByItem.sorted { $0.frame.minY < $1.frame.minY }
        maximumItemHeight = attributesByItem.lazy.map(\.frame.height).max() ?? 0
        contentSize = CGSize(width: width, height: columnHeights.max() ?? 0)
        preparedWidth = width
    }

    override var collectionViewContentSize: CGSize { contentSize }

    override func layoutAttributesForElements(
        in rect: CGRect
    ) -> [UICollectionViewLayoutAttributes]? {
        let earliestY = rect.minY - maximumItemHeight
        let start = firstAttributeIndex(atOrAfter: earliestY)
        var result: [UICollectionViewLayoutAttributes] = []

        for attributes in attributesByMinY[start...] {
            if attributes.frame.minY > rect.maxY { break }
            if attributes.frame.intersects(rect) {
                result.append(attributes)
            }
        }
        return result
    }

    override func layoutAttributesForItem(
        at indexPath: IndexPath
    ) -> UICollectionViewLayoutAttributes? {
        guard attributesByItem.indices.contains(indexPath.item) else { return nil }
        return attributesByItem[indexPath.item]
    }

    override func shouldInvalidateLayout(forBoundsChange newBounds: CGRect) -> Bool {
        guard let collectionView else { return false }
        return newBounds.width != collectionView.bounds.width
    }

    private func columnIndex(for itemIndex: Int, heights: [CGFloat]) -> Int {
        guard options.assignment == .balanced else {
            return itemIndex % options.columnCount
        }

        var shortest = 0
        for index in heights.indices.dropFirst()
            where heights[index] < heights[shortest] - 0.5 {
            shortest = index
        }
        return shortest
    }

    private func firstAttributeIndex(atOrAfter minY: CGFloat) -> Int {
        var lower = 0
        var upper = attributesByMinY.count
        while lower < upper {
            let middle = (lower + upper) / 2
            if attributesByMinY[middle].frame.minY < minY {
                lower = middle + 1
            } else {
                upper = middle
            }
        }
        return lower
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
    private let photos: [PreviewPhoto] = (0..<100).map { seed in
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
            horizontalSpacing: 16,
            verticalSpacing: 12
        ) { photo in
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(hue: photo.hue, saturation: 0.5, brightness: 0.85))
                .overlay {
                    Text("\(photo.id)")
                        .font(.caption)
                        .foregroundStyle(.white)
                }
        }
        .padding(.horizontal, 16)
    }
}

#Preview("Colored Rectangles") {
    MasonryPreview()
}
