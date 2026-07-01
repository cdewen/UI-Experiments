//
//  Reorder.swift
//  UI Experiments
//
//  Created by Carter Ewen on 6/30/26.
//

import SwiftUI

struct NavTab: View {
    var color: Color
    var onDelete: () -> Void

    var body: some View {
        ConcentricRectangle(corners: .concentric(minimum: 16))
            .fill(color)
            .aspectRatio(1, contentMode: .fit)
            .overlay(alignment: .topTrailing) {
                Button(action: onDelete) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title2)
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, .black.opacity(0.3))
                }
                .padding(8)
            }
    }
}

struct ColorTab: SortableGridProtocol {
    let id = UUID()
    var color: Color
}

struct ReorderView: View {
    @State private var tabs: [ColorTab] = [
        .red, .orange, .yellow, .green, .blue, .indigo, .purple
    ].map { ColorTab(color: $0) }

    private let palette: [Color] = [
        .red, .orange, .yellow, .green, .mint, .teal,
        .cyan, .blue, .indigo, .purple, .pink, .brown
    ]

    var body: some View {
        Group {
            if tabs.isEmpty {
                ContentUnavailableView(
                    "No Tabs",
                    systemImage: "square.grid.2x2",
                    description: Text("Tabs you add will show up here.")
                )
            } else {
                SortableGridView(
                    isScrollable: true,
                    config: SortableGridConfig(spacing: 16),
                    items: $tabs
                ) { tab in
                    NavTab(color: tab.color) {
                        withAnimation(.snappy(duration: 0.3)) {
                            tabs.removeAll { $0.id == tab.id }
                        }
                    }
                } draggingPreview: { tab in
                    NavTab(color: tab.color, onDelete: {})
                } onDraggingChange: { _, _, _ in
                }
            }
        }
        .overlay(alignment: .bottomTrailing) {
            Button {
                withAnimation(.snappy(duration: 0.3)) {
                    tabs.append(ColorTab(color: palette.randomElement() ?? .gray))
                }
            } label: {
                Image(systemName: "plus")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 56, height: 56)
                    .background(.tint, in: .circle)
                    .shadow(radius: 4, y: 2)
            }
            .padding(.trailing)
        }
    }
}

// MARK: - Sortable Grid
// Based on a sortable grid by Balaji Venkatesh (28/01/26).

protocol SortableGridProtocol: Identifiable {}

struct SortableGridView<Content: View, DraggingPreview: View, Data: RandomAccessCollection>: View where Data.Element: SortableGridProtocol, Data: MutableCollection, Data: RangeReplaceableCollection {

    private let columnCount = 2

    /// I dont want this property to be dynamically updating, that's why @State added here!
    @State var isScrollable: Bool
    var config: SortableGridConfig
    @Binding var items: Data
    @ViewBuilder var content: (Data.Element) -> Content
    @ViewBuilder var draggingPreview: (Data.Element) -> DraggingPreview
    var onDraggingChange: (_ location: CGPoint, _ offset: CGSize, _ isDragging: Bool) -> ()
    /// View Properties
    @State private var isDragging: Bool = false
    @State private var draggingItem: Data.Element?
    @State private var draggingStartRect: CGRect?
    @State private var draggingOffset: CGSize = .zero
    @State private var swapLock: Bool = false
    /// Cell frames keyed by item id — kept out of the model so a removed
    /// row can't write back through a stale binding and crash.
    @State private var positions: [Data.Element.ID: CGRect] = [:]

    var body: some View {
        Group {
            if isScrollable {
                ScrollView(.vertical) {
                    GridContent()
                }
            } else {
                GridContent()
            }
        }
        .overlay(alignment: .topLeading) {
            if let draggingItem, let draggingStartRect {
                draggingPreview(draggingItem)
                    .disabled(true)
                    .allowsHitTesting(false)
                    .frame(width: draggingStartRect.width, height: draggingStartRect.height)
                    .animation(.snappy(duration: 0.3, extraBounce: 0)) { content in
                        content
                            .scaleEffect(isDragging ? config.previewScale : 1)
                    }
                    .offset(x: draggingStartRect.minX, y: draggingStartRect.minY)
                    .offset(draggingOffset)
            }
        }
        /// Disabling Interaction while there is an active dragging item
        .allowsHitTesting(draggingItem == nil)
        .coordinateSpace(.named("SORTABLEGRID"))
    }

    @ViewBuilder
    private func GridContent() -> some View {
        let columns: [GridItem] = Array(repeating: GridItem(spacing: config.spacing), count: columnCount)

        LazyVGrid(columns: columns, spacing: config.spacing) {
            ForEach(items) { item in
                content(item)
                    .opacity(draggingItem?.id == item.id ? 0 : 1)
                    /// Optional!
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .onGeometryChange(for: CGRect.self) {
                        $0.frame(in: .named("SORTABLEGRID"))
                    } action: { newValue in
                        positions[item.id] = newValue
                    }
                    .gesture(
                        CustomLongPressGesture(onChanged: { location, offset in
                            if draggingItem == nil {
                                draggingItem = item
                                draggingStartRect = positions[item.id]
                                DispatchQueue.main.async {
                                    isDragging = true
                                }
                            }

                            draggingOffset = offset
                            reorderData(location: location)
                            onDraggingChange(location, offset, true)
                        }, onEnd: {
                            onDraggingChange(.zero, .zero, false)
                            /// Helps to Update the position value when there is any pending!
                            DispatchQueue.main.async {
                                withAnimation(.snappy(duration: 0.3, extraBounce: 0), completionCriteria: .logicallyComplete) {
                                    isDragging = false
                                    draggingOffset = .zero
                                    /// If there is a change in the dragging items location, then we updating the start location property to reflect the changes
                                    if let draggingItem {
                                        draggingStartRect = positions[draggingItem.id]
                                    }
                                } completion: {
                                    draggingItem = nil
                                    draggingStartRect = nil
                                }
                            }
                        })
                    )
                    .transition(.scale(scale: 0.8).combined(with: .opacity))
            }
        }
        .padding(config.spacing)
    }

    private func reorderData(location: CGPoint) {
        /// Finding Source Index
        if let draggingItem,
           let sourceIndex = items.firstIndex(where: { $0.id == draggingItem.id }), !swapLock {
            /// Finding Destination Index
            let destIndex = items.firstIndex(where: {
                positions[$0.id]?.contains(location) ?? false
            })

            guard let destIndex, destIndex != sourceIndex else { return }

            /// Swapping Items
            swapLock = true
            withAnimation(.snappy(duration: 0.25, extraBounce: 0)) {
                let item = items.remove(at: sourceIndex)
                items.insert(item, at: destIndex)
            }

            /// A Little Saftey
            DispatchQueue.main.async {
                swapLock = false
            }
        }
    }
}

struct SortableGridConfig {
    var spacing: CGFloat = 10
    var previewScale: CGFloat = 1.06
    /// Add More Properties According To Your Needs!
}

fileprivate struct CustomLongPressGesture: UIGestureRecognizerRepresentable {
    var duration: CGFloat = 0.16
    var onChanged: (_ location: CGPoint, _ offset: CGSize) -> ()
    var onEnd: () -> ()
    /// View Properties
    @State private var startLocation: CGPoint?
    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let gesture = UILongPressGestureRecognizer()
        gesture.minimumPressDuration = duration
        gesture.numberOfTapsRequired = 0
        gesture.numberOfTouchesRequired = 1
        return gesture
    }

    func updateUIGestureRecognizer(_ recognizer: UILongPressGestureRecognizer, context: Context) {  }

    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        let state = recognizer.state
        let location = recognizer.location(in: recognizer.view)
        /// Converting Location into Translation by storing the first starting location
        /// As this avoids the usage of another gesture (Pan)

        switch state {
        case .began, .changed:
            if startLocation == nil { startLocation = location }
            guard let startLocation else { return }
            let translation: CGSize = .init(
                width: location.x - startLocation.x,
                height: location.y - startLocation.y
            )

            let localSpaceLocation = context.converter.convert(globalPoint: location, to: .named("SORTABLEGRID"))
            onChanged(localSpaceLocation, translation)
        default:
            startLocation = nil
            onEnd()
        }
    }
}

#Preview {
    ReorderView()
}
