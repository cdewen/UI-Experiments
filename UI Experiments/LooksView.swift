//
//  LooksView.swift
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

struct LooksView: View {
    @State private var scale: CGFloat = 2
    @State private var gestureStartScale: CGFloat = 2
    @State private var selectedIndex: Int?
    @State private var pageIndex = 0
    @State private var transitionProgress: CGFloat = 0
    @State private var isHeroVisible = false
    @State private var isPagerVisible = false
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
    private let closeAnimation = Animation.spring(
        response: 0.25,
        dampingFraction: 0.98
    )

    private func clamp(_ value: CGFloat) -> CGFloat {
        min(max(value, 2), 6)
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
                    .opacity(1 - transitionProgress)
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
            Color(.systemBackground)
                .ignoresSafeArea()
                .opacity(transitionProgress)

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
        .simultaneousGesture(
            DragGesture(minimumDistance: 20)
                .onEnded { value in
                    let isVertical = value.translation.height > abs(value.translation.width)
                    if isVertical && value.translation.height > 150 {
                        closeDetail()
                    }
                }
        )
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

            Image(allImages[selectedIndex])
                .resizable()
                .scaledToFit()
                .frame(width: rect.width, height: rect.height)
                .position(x: rect.midX, y: rect.midY)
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
            transitionProgress = 0
        } completion: {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                selectedIndex = nil
                isHeroVisible = false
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
        LooksView()
    }
}
