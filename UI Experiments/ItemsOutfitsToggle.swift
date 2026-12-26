//
//  ItemsOutfitsToggle.swift
//  UI Experiments
//

import SwiftUI

private enum ItemsOutfitsSelection: Hashable {
    case items
    case outfits
}

private struct ClosetEntry: Identifiable, Hashable {
    let id: String
    let imageName: String
    let caption: String
}

private enum ClosetFrameID: Hashable {
    case thumbnail(String)
    case detail
}

private struct ClosetFrames: PreferenceKey {
    static var defaultValue: [ClosetFrameID: Anchor<CGRect>] = [:]

    static func reduce(
        value: inout [ClosetFrameID: Anchor<CGRect>],
        nextValue: () -> [ClosetFrameID: Anchor<CGRect>]
    ) {
        value.merge(nextValue()) { _, new in new }
    }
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
                    size: 24,
                    weight: isSelected ? .black : .light,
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
        static let selectionAnimation = Animation.smooth(duration: 0.2)
    }

    private let itemEntries: [ClosetEntry] = {
        let tops = [
            "Our Legacy Cinema Print Cotton Tee",
            "Marni Sunset Stripe Mohair Sweater",
            "032c Green Core Skull T-Shirt",
        ]
        let pants = [
            "Entire Studios Slate Satin Wide-Leg Pants",
            "Lemaire Chalk Corduroy Easy Trousers",
            "Wales Bonner Ebony Track Pants",
        ]

        return (1..<4).flatMap { index in
            let top = ClosetEntry(
                id: "item-top-\(index)",
                imageName: "top\(index)",
                caption: tops[index - 1]
            )
            let pants = ClosetEntry(
                id: "item-pants-\(index)",
                imageName: "pants\(index)",
                caption: pants[index - 1]
            )

            return index.isMultiple(of: 2)
                ? [top, pants]
                : [pants, top]
        }
    }()

    private let outfitEntries: [ClosetEntry] = {
        let captions = [
            "Prada Cotton Shirt, Indigo Circle Jeans",
            "Balenciaga Logo Denim, Pleated Trousers",
            "Bottega Veneta Pouch, Washed Wide-Leg Pants",
            "Dries Van Noten Knit, Relaxed Wool Trousers",
        ]

        return (1...13).map { index in
            ClosetEntry(
                id: "outfit-\(index)",
                imageName: "img\(index)",
                caption: captions[(index - 1) % captions.count]
            )
        }
    }()

    @State private var selection: ItemsOutfitsSelection? = .items
    @State private var toolbarFrame: CGRect = .zero
    @State private var selectorSize: CGSize = .zero

    @State private var scale: CGFloat = 2
    @State private var gestureStartScale: CGFloat = 2
    @GestureState private var isPinching = false

    @State private var detailCollection: ItemsOutfitsSelection = .items
    @State private var selectedEntryID: String?
    @State private var gridScrollTarget: String?
    @State private var transitionProgress: CGFloat = 0
    @State private var isShowingHero = false
    @State private var dismissDrag: CGSize = .zero
    @State private var isDraggingToDismiss = false
    @State private var isShowingDetailToolbar = false

    private let openAnimation = Animation.spring(
        response: 0.29,
        dampingFraction: 0.98
    )
    private let closeAnimation = Motion.dismiss
    private let sensitivity: CGFloat = 2.2

    private var activeEntries: [ClosetEntry] {
        detailCollection == .items ? itemEntries : outfitEntries
    }

    private var selectedEntry: ClosetEntry? {
        guard let selectedEntryID else { return nil }
        return activeEntries.first { $0.id == selectedEntryID }
    }

    private var currentIndex: Int {
        guard let selectedEntryID else { return 0 }
        return activeEntries.firstIndex { $0.id == selectedEntryID } ?? 0
    }

    private var detailSelection: Binding<String?> {
        Binding(
            get: { selectedEntryID },
            set: { entryID in
                guard !isShowingHero else { return }
                selectedEntryID = entryID
            }
        )
    }

    private var gridOpacity: Double {
        1 - min(1, Double(transitionProgress) * Motion.gridFadeMultiplier)
    }

    private var magnify: some Gesture {
        MagnificationGesture()
            .updating($isPinching) { _, state, _ in
                state = true
            }
            .onChanged { value in
                let delta = -CGFloat(log2(Double(value)))
                scale = clamp(gestureStartScale + delta * sensitivity)
            }
            .onEnded { _ in
                gestureStartScale = scale
            }
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Color(.systemBackground)
                    .ignoresSafeArea()

                pages
                    .opacity(gridOpacity)
                    .allowsHitTesting(selectedEntryID == nil)

                if selectedEntry != nil {
                    detail
                }

                selectorSizeReader
            }
            .overlayPreferenceValue(ClosetFrames.self) { frames in
                heroLayer(frames: frames, proxy: proxy)
            }
        }
        .onChange(of: selectedEntryID) { _, newID in
            guard !isShowingHero else { return }
            gridScrollTarget = newID
        }
        .overlay {
            GeometryReader { overlayProxy in
                let overlayFrame = overlayProxy.frame(in: .global)

                ItemsOutfitsSelectionControl(selection: selection)
                    .frame(
                        width: toolbarFrame.width,
                        height: toolbarFrame.height
                    )
                    .position(
                        x: toolbarFrame.midX - overlayFrame.minX,
                        y: toolbarFrame.midY - overlayFrame.minY
                    )
                    .opacity(
                        toolbarFrame == .zero || isShowingDetailToolbar
                            ? 0
                            : 1
                    )
                    .allowsHitTesting(false)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(isShowingDetailToolbar)
        .toolbar { toolbarContent }
        .animation(Layout.selectionAnimation, value: selection)
    }

    private var pages: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                galleryGrid(entries: itemEntries, collection: .items)
                    .containerRelativeFrame(.horizontal)
                    .id(ItemsOutfitsSelection.items)

                galleryGrid(entries: outfitEntries, collection: .outfits)
                    .containerRelativeFrame(.horizontal)
                    .id(ItemsOutfitsSelection.outfits)
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $selection)
        .scrollIndicators(.hidden)
        .scrollDisabled(isPinching || selectedEntryID != nil)
    }

    private func galleryGrid(
        entries: [ClosetEntry],
        collection: ItemsOutfitsSelection
    ) -> some View {
        let columns = Array(
            repeating: GridItem(.flexible()),
            count: Int(scale)
        )
        let thumbnailAspect: CGFloat = collection == .items ? 2 / 3 : 1 / 3

        return ScrollViewReader { scrollProxy in
            ScrollView(showsIndicators: false) {
                LazyVGrid(
                    columns: columns
                ) {
                    ForEach(entries) { entry in
                        Image(entry.imageName)
                            .resizable()
                            .scaledToFit()
                            .aspectRatio(thumbnailAspect, contentMode: .fit)
                            .opacity(selectedEntryID == entry.id ? 0 : 1)
                            .anchorPreference(
                                key: ClosetFrames.self,
                                value: .bounds
                            ) {
                                [.thumbnail(entry.id): $0]
                            }
                            .id(entry.id)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                openDetail(entry: entry, collection: collection)
                            }
                    }
                }
                .padding(.horizontal, 16)
            }
            .scrollDisabled(isPinching || selectedEntryID != nil)
            .highPriorityGesture(magnify)
            .onChange(of: gridScrollTarget) { _, newID in
                guard let newID, entries.contains(where: { $0.id == newID }) else {
                    return
                }
                scrollProxy.scrollTo(newID, anchor: .center)
            }
        }
    }

    private var detail: some View {
        VStack {
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(activeEntries) { entry in
                        Image(entry.imageName)
                            .resizable()
                            .scaledToFit()
                            .containerRelativeFrame(.horizontal)
                            .scrollTransition(.interactive, axis: .horizontal) { content, phase in
                                content
                                    .offset(y: abs(phase.value) * 50)
                                    .opacity(1 - abs(phase.value))
                            }
                            .id(entry.id)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollIndicators(.hidden)
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: detailSelection)
            .scrollDisabled(isDraggingToDismiss)
            .opacity(isShowingHero ? 0 : 1)
            .anchorPreference(key: ClosetFrames.self, value: .bounds) {
                [.detail: $0]
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            HStack(alignment: .top, spacing: 16) {
                Text("\(currentIndex + 1) / \(activeEntries.count)")

                Text(selectedEntry?.caption ?? "")
                    .lineLimit(2, reservesSpace: true)

                Spacer()
            }
            .environment(\._lineHeightMultiple, 0.8)
            .fontDesign(.serif)
            .font(.footnote)
            .padding(.horizontal, 16)
            .opacity(transitionProgress)
        }
        .contentShape(Rectangle())
        .simultaneousGesture(dismissGesture)
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        if isShowingDetailToolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button(action: closeDetail) {
                    Image(systemName: "xmark")
                        .foregroundStyle(.primary)
                }
                .accessibilityLabel("Close")
            }
        } else {
            ToolbarItem(placement: .principal) {
                ToolbarSelectionHitTarget(
                    selection: $selection,
                    selectorSize: selectorSize,
                    onFrameChange: { frame in
                        toolbarFrame = frame
                    }
                )
            }
            .sharedBackgroundVisibility(.hidden)

            ToolbarItem(placement: .topBarTrailing) {
                Button {
                } label: {
                    Image(systemName: "person.fill")
                }
                .accessibilityLabel("Profile")
            }
        }
    }

    @ViewBuilder
    private func heroLayer(
        frames: [ClosetFrameID: Anchor<CGRect>],
        proxy: GeometryProxy
    ) -> some View {
        if let selectedEntry,
           let sourceAnchor = frames[.thumbnail(selectedEntry.id)],
           let targetAnchor = frames[.detail] {
            let source = proxy[sourceAnchor]
            let target = proxy[targetAnchor]
            let rect = source.interpolated(
                to: target,
                progress: transitionProgress
            )
            let pull = max(0, dismissDrag.height)
            let dragScale = 1 - pull / Motion.dragScaleDivisor

            Image(selectedEntry.imageName)
                .resizable()
                .scaledToFit()
                .frame(width: rect.width, height: rect.height)
                .scaleEffect(dragScale)
                .position(
                    x: rect.midX + dismissDrag.width,
                    y: rect.midY + dismissDrag.height
                )
                .opacity(isShowingHero ? 1 : 0)
                .allowsHitTesting(false)
        }
    }

    private func openDetail(
        entry: ClosetEntry,
        collection: ItemsOutfitsSelection
    ) {
        gridScrollTarget = nil
        detailCollection = collection
        transitionProgress = 0
        isShowingHero = true
        selectedEntryID = entry.id
        dismissDrag = .zero
        isDraggingToDismiss = false

        withAnimation(openAnimation) {
            isShowingDetailToolbar = true
            transitionProgress = 1
        } completion: {
            withoutAnimation {
                isShowingHero = false
                gridScrollTarget = entry.id
            }
        }
    }

    private func closeDetail() {
        guard selectedEntryID != nil else { return }

        withoutAnimation {
            isShowingHero = true
        }

        withAnimation(closeAnimation) {
            isShowingDetailToolbar = false
            dismissDrag = .zero
            transitionProgress = 0
        } completion: {
            withoutAnimation {
                selectedEntryID = nil
                isShowingHero = false
                isDraggingToDismiss = false
            }
        }
    }

    private var dismissGesture: some Gesture {
        DragGesture(minimumDistance: Motion.dragMinimumDistance)
            .onChanged { value in
                let isDownward = value.translation.height > 0
                let isVertical = value.translation.height > abs(value.translation.width)

                guard isDraggingToDismiss || (isDownward && isVertical) else {
                    return
                }

                if !isDraggingToDismiss {
                    withoutAnimation {
                        isDraggingToDismiss = true
                        isShowingHero = true
                    }
                }

                dismissDrag = value.translation
                let reveal = max(
                    0,
                    value.translation.height - Motion.revealDeadZone
                ) / Motion.revealDistance
                transitionProgress = 1 - min(1, reveal)
            }
            .onEnded { value in
                guard isDraggingToDismiss else { return }

                let commit = value.translation.height > Motion.commitDistance
                    || value.predictedEndTranslation.height
                        > Motion.predictedCommitDistance

                withAnimation(closeAnimation) {
                    if commit {
                        isShowingDetailToolbar = false
                    }
                    dismissDrag = .zero
                    transitionProgress = commit ? 0 : 1
                } completion: {
                    withoutAnimation {
                        if commit {
                            selectedEntryID = nil
                        }
                        isShowingHero = false
                        isDraggingToDismiss = false
                    }
                }
            }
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

    private func withoutAnimation(_ updates: () -> Void) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction, updates)
    }

    private func clamp(_ value: CGFloat) -> CGFloat {
        min(max(value, 2), 6)
    }
}

private extension CGRect {
    func interpolated(to other: CGRect, progress: CGFloat) -> CGRect {
        CGRect(
            x: minX + (other.minX - minX) * progress,
            y: minY + (other.minY - minY) * progress,
            width: width + (other.width - width) * progress,
            height: height + (other.height - height) * progress
        )
    }
}

#Preview {
    NavigationStack {
        ItemsOutfitsToggle()
    }
}
