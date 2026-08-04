//
//  LookbookGallery.swift
//  UI Experiments
//
//  Created by Carter Ewen on 6/2/25.
//

import SwiftUI

private enum LookFrameID: Hashable {
    case thumbnail(Int)
    case detail
}

private struct LookFrames: PreferenceKey {
    static var defaultValue: [LookFrameID: Anchor<CGRect>] = [:]

    static func reduce(
        value: inout [LookFrameID: Anchor<CGRect>],
        nextValue: () -> [LookFrameID: Anchor<CGRect>]
    ) {
        value.merge(nextValue()) { _, new in new }
    }
}

struct LookbookGalleryView: View {
    @State private var scale: CGFloat = 2
    @State private var gestureStartScale: CGFloat = 2
    @State private var selectedIndex: Int?
    @State private var pageIndex = 0
    @State private var transitionProgress: CGFloat = 0
    @State private var isHeroVisible = false
    @State private var isPagerVisible = false
    @State private var dismissDrag: CGSize = .zero
    @State private var isDraggingToDismiss = false
    @GestureState private var isPinching = false
    @Environment(\.dismiss) private var dismiss

    private let sensitivity: CGFloat = 2.2
    private let allImages = (1...13).map { "img\($0)" }
    private let captions = [
        "Prada Cotton Shirt, Edward Cummings Circle Window Jeans in Indigo Blue Wash",
        "Balenciaga B-Logo Denim Jacket, Made up designer pants",
        "Bottega Veneta Intrecciato Pouch, Sick ass pants"
    ]

    private let openAnimation = Animation.spring(
        response: 0.29,
        dampingFraction: 0.98
    )
    private let closeAnimation = Motion.dismiss

    private func clamp(_ value: CGFloat) -> CGFloat {
        min(max(value, 2), 6)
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
                grid
                    .opacity(gridOpacity)
                    .allowsHitTesting(selectedIndex == nil)

                if selectedIndex != nil {
                    detail
                }
            }
            .overlayPreferenceValue(LookFrames.self) { frames in
                heroLayer(frames: frames, proxy: proxy)
            }
        }
        .toolbar { toolbarContent }
        .navigationBarBackButtonHidden(true)
        .onChange(of: pageIndex) { _, newIndex in
            guard selectedIndex != nil else { return }
            selectedIndex = newIndex
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        if selectedIndex == nil {
            ToolbarItemGroup(placement: .topBarLeading) {
                HStack {
                    Text("Looks")
                        .padding(.vertical)
                        .padding(.leading)

                    Button("Items") {
                        dismiss()
                    }
                    .foregroundStyle(.gray)
                    .padding()
                    .buttonStyle(.plain)
                }
                .fixedSize(horizontal: true, vertical: true)
                .font(.subheadline)
                .fontDesign(.serif)
            }
        } else {
            ToolbarItem(placement: .topBarLeading) {
                Button(action: closeDetail) {
                    Image(systemName: "xmark")
                        .foregroundStyle(.black)
                }
            }
        }
    }

    private var grid: some View {
        let columns = Array(repeating: GridItem(.flexible()), count: Int(scale))

        return ScrollViewReader { scrollProxy in
            ScrollView(showsIndicators: false) {
                LazyVGrid(columns: columns) {
                    ForEach(allImages.indices, id: \.self) { index in
                        Image(allImages[index])
                            .resizable()
                            .scaledToFill()
                            .aspectRatio(1 / 3, contentMode: .fit)
                            .clipped()
                            .opacity(selectedIndex == index ? 0 : 1)
                            .anchorPreference(
                                key: LookFrames.self,
                                value: .bounds
                            ) {
                                [.thumbnail(index): $0]
                            }
                            .id(index)
                            .contentShape(Rectangle())
                            .onTapGesture { openDetail(at: index) }
                    }
                }
                .padding(.horizontal)
            }
            .scrollDisabled(isPinching || selectedIndex != nil)
            .highPriorityGesture(magnify)
            .onChange(of: pageIndex) { _, newIndex in
                guard selectedIndex != nil else { return }
                scrollProxy.scrollTo(newIndex, anchor: .center)
            }
        }
    }

    private var detail: some View {
        ZStack {
            VStack {
                TabView(selection: $pageIndex) {
                    ForEach(allImages.indices, id: \.self) { index in
                        Image(allImages[index])
                            .resizable()
                            .scaledToFit()
                            .tag(index)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .background(Color.clear)
                .opacity(isPagerVisible ? 1 : 0)
                .anchorPreference(key: LookFrames.self, value: .bounds) {
                    [.detail: $0]
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                HStack(alignment: .top, spacing: 16) {
                    Text("\(pageIndex + 1) / \(allImages.count)")

                    Text(captions[pageIndex % captions.count])
                        .lineLimit(2, reservesSpace: true)

                    Spacer()
                }
                .environment(\._lineHeightMultiple, 0.8)
                .fontDesign(.serif)
                .font(.footnote)
                .padding(.horizontal)
                .opacity(transitionProgress)
            }
        }
        .contentShape(Rectangle())
        .simultaneousGesture(dismissGesture)
    }

    @ViewBuilder
    private func heroLayer(
        frames: [LookFrameID: Anchor<CGRect>],
        proxy: GeometryProxy
    ) -> some View {
        if let selectedIndex,
           let sourceAnchor = frames[.thumbnail(selectedIndex)],
           let targetAnchor = frames[.detail] {
            let source = proxy[sourceAnchor]
            let target = proxy[targetAnchor]
            let rect = source.lerp(to: target, progress: transitionProgress)
            let pull = max(0, dismissDrag.height)
            let dragScale = 1 - pull / Motion.dragScaleDivisor

            Image(allImages[selectedIndex])
                .resizable()
                .scaledToFit()
                .frame(width: rect.width, height: rect.height)
                .scaleEffect(dragScale)
                .position(
                    x: rect.midX + dismissDrag.width,
                    y: rect.midY + dismissDrag.height
                )
                .opacity(isHeroVisible ? 1 : 0)
                .allowsHitTesting(false)
        }
    }

    private func openDetail(at index: Int) {
        pageIndex = index
        selectedIndex = index
        transitionProgress = 0
        isHeroVisible = true
        isPagerVisible = false
        dismissDrag = .zero
        isDraggingToDismiss = false

        withAnimation(openAnimation) {
            transitionProgress = 1
        } completion: {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                isHeroVisible = false
                isPagerVisible = true
            }
        }
    }

    private func closeDetail() {
        guard selectedIndex != nil else { return }

        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            isPagerVisible = false
            isHeroVisible = true
        }

        withAnimation(closeAnimation) {
            dismissDrag = .zero
            transitionProgress = 0
        } completion: {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                selectedIndex = nil
                isHeroVisible = false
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
                    var transaction = Transaction()
                    transaction.disablesAnimations = true
                    withTransaction(transaction) {
                        isDraggingToDismiss = true
                        isPagerVisible = false
                        isHeroVisible = true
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
                    || value.predictedEndTranslation.height > Motion.predictedCommitDistance

                withAnimation(closeAnimation) {
                    dismissDrag = .zero
                    transitionProgress = commit ? 0 : 1
                } completion: {
                    var transaction = Transaction()
                    transaction.disablesAnimations = true
                    withTransaction(transaction) {
                        isDraggingToDismiss = false
                        if commit {
                            selectedIndex = nil
                            isHeroVisible = false
                        } else {
                            isHeroVisible = false
                            isPagerVisible = true
                        }
                    }
                }
            }
    }
}

private extension CGRect {
    func lerp(to other: CGRect, progress: CGFloat) -> CGRect {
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
    LookbookGalleryView()
    }
}
