//
//  ItemsOutfitsToggle.swift
//  UI Experiments
//

import SwiftUI

private enum ItemsOutfitsSelection: Hashable {
    case items
    case outfits
}

private struct ItemsOutfitsSelectionControl: View {
    let selection: ItemsOutfitsSelection?

    var body: some View {
        HStack {
            label("Items", for: .items)
            label("Outfits", for: .outfits)
        }
    }

    private func label(
        _ title: String,
        for labelSelection: ItemsOutfitsSelection
    ) -> some View {
        let isSelected = selection == labelSelection

        return Text(title)
            .font(
                .system(
                    size: 26,
                    weight: isSelected ? .heavy : .light,
                    design: .serif
                )
            )
            .contentTransition(.interpolate)
            .kerning(isSelected ? 4 : 0)
            .foregroundStyle(isSelected ? .primary : .secondary)
    }
}

private struct ToolbarSelectionHitTarget: View {
    @Binding var selection: ItemsOutfitsSelection?
    let selectorSize: CGSize
    let onFrameChange: (CGRect) -> Void

    var body: some View {
        HStack(spacing: 0) {
            selectionButton("Items", selection: .items)
            selectionButton("Outfits", selection: .outfits)
        }
        .frame(
            width: max(selectorSize.width, 1),
            height: max(selectorSize.height, 44)
        )
        .onGeometryChange(for: CGRect.self) { geometry in
            geometry.frame(in: .global)
        } action: { frame in
            onFrameChange(frame)
        }
    }

    private func selectionButton(
        _ accessibilityLabel: String,
        selection newSelection: ItemsOutfitsSelection
    ) -> some View {
        Button {
            guard selection != newSelection else { return }
            selection = newSelection
        } label: {
            Color.primary
                .opacity(0.001)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityLabel(accessibilityLabel)
    }
}

struct ItemsOutfitsToggle: View {
    private enum Layout {
        static let toolbarHeight: CGFloat = 44
        static let selectionAnimation = Animation.smooth(duration: 0.2)
    }

    private let itemColors: [Color] = [
        Color(red: 0.95, green: 0.32, blue: 0.38),
        Color(red: 0.98, green: 0.64, blue: 0.22),
        Color(red: 0.30, green: 0.72, blue: 0.53),
        Color(red: 0.25, green: 0.58, blue: 0.93),
        Color(red: 0.48, green: 0.36, blue: 0.86),
        Color(red: 0.90, green: 0.35, blue: 0.69),
    ]

    private let outfitColors: [Color] = [
        Color(red: 0.13, green: 0.18, blue: 0.27),
        Color(red: 0.46, green: 0.30, blue: 0.24),
        Color(red: 0.71, green: 0.64, blue: 0.52),
        Color(red: 0.32, green: 0.43, blue: 0.36),
        Color(red: 0.58, green: 0.53, blue: 0.67),
    ]

    @State private var selection: ItemsOutfitsSelection? = .items
    @State private var toolbarFrame: CGRect = .zero
    @State private var contentFrame: CGRect = .zero
    @State private var selectorSize: CGSize = .zero

    var body: some View {
        ZStack {
            Color(.systemBackground)
                .ignoresSafeArea()

            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    itemsPage
                        .containerRelativeFrame(.horizontal)
                        .id(ItemsOutfitsSelection.items)

                    outfitsPage
                        .containerRelativeFrame(.horizontal)
                        .id(ItemsOutfitsSelection.outfits)
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $selection)
            .scrollIndicators(.hidden)

            selectorSizeReader
        }
        .onGeometryChange(for: CGRect.self) { geometry in
            geometry.frame(in: .global)
        } action: { frame in
            contentFrame = frame
        }
        .onChange(of: contentFrame.size) { oldSize, newSize in
            if oldSize != .zero, oldSize != newSize {
                toolbarFrame = .zero
            }
        }
        .overlay(alignment: .top) {
            ItemsOutfitsSelectionControl(selection: selection)
                .frame(height: toolbarVisualHeight)
                .offset(
                    x: toolbarHorizontalOffset,
                    y: toolbarVerticalOffset
                )
                .allowsHitTesting(false)
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                ToolbarSelectionHitTarget(
                    selection: $selection,
                    selectorSize: selectorSize,
                    onFrameChange: { frame in
                        if toolbarFrame == .zero {
                            toolbarFrame = frame
                        }
                    }
                )
            }
            .sharedBackgroundVisibility(.hidden)

            ToolbarItem(placement: .topBarTrailing) {
                Button {
                } label: {
                    Image(systemName: "ellipsis")
                }
                .accessibilityLabel("More")
            }
        }
        .animation(Layout.selectionAnimation, value: selection)
    }

    private var itemsPage: some View {
        ScrollView {
            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: 16),
                    GridItem(.flexible()),
                ],
                spacing: 16
            ) {
                ForEach(itemColors.indices, id: \.self) { index in
                    Rectangle()
                        .fill(itemColors[index])
                        .frame(height: 180)
                }
            }
            .padding(16)
        }
        .scrollIndicators(.hidden)
    }

    private var outfitsPage: some View {
        ScrollView {
            LazyVStack(spacing: 16) {
                ForEach(outfitColors.indices, id: \.self) { index in
                    Rectangle()
                        .fill(outfitColors[index])
                        .frame(height: 260)
                }
            }
            .padding(16)
        }
        .scrollIndicators(.hidden)
    }

    private var selectorSizeReader: some View {
        ZStack {
            ItemsOutfitsSelectionControl(selection: .items)
            ItemsOutfitsSelectionControl(selection: .outfits)
        }
        .fixedSize()
        .hidden()
        .accessibilityHidden(true)
        .onGeometryChange(for: CGSize.self) { geometry in
            geometry.size
        } action: { size in
            selectorSize = size
        }
    }

    private var toolbarVisualHeight: CGFloat {
        toolbarFrame.height > 0
            ? toolbarFrame.height
            : max(selectorSize.height, Layout.toolbarHeight)
    }

    private var toolbarHorizontalOffset: CGFloat {
        guard toolbarFrame.width > 0 else { return 0 }

        return toolbarFrame.midX - contentFrame.midX
    }

    private var toolbarVerticalOffset: CGFloat {
        guard toolbarFrame.height > 0 else { return -Layout.toolbarHeight }

        return toolbarFrame.midY
            - contentFrame.minY
            - toolbarVisualHeight / 2
    }
}

#Preview {
    NavigationStack {
        ItemsOutfitsToggle()
    }
}
