//
//  ZoomList.swift
//  UI Experiments
//
//  Created by Carter Ewen on 8/16/26.
//

import SwiftUI

// MARK: - Data

struct ZoomListItem: Identifiable, Hashable {
    let id: UUID
    var title: String

    init(id: UUID = UUID(), title: String) {
        self.id = id
        self.title = title
    }
}

struct ZoomListSection: Identifiable, Hashable {
    let id: UUID
    var title: String

    /// IDs are stored instead of item copies. Their order here is the section
    /// order and is intentionally independent of the global order.
    var itemIDs: [ZoomListItem.ID]

    init(
        id: UUID = UUID(),
        title: String,
        itemIDs: [ZoomListItem.ID]
    ) {
        self.id = id
        self.title = title
        self.itemIDs = itemIDs
    }
}

struct ZoomListData {
    /// This is both the source of truth for every item and the global order.
    var globalItems: [ZoomListItem]
    var sections: [ZoomListSection]

    init(
        globalItems: [ZoomListItem],
        sections: [ZoomListSection]
    ) {
        let globalIDs = globalItems.map(\.id)
        let sectionIDs = sections.map(\.id)
        let placedItemIDs = sections.flatMap(\.itemIDs)

        precondition(
            Set(globalIDs).count == globalIDs.count,
            "Every global item must have a unique ID."
        )
        precondition(
            Set(sectionIDs).count == sectionIDs.count,
            "Every section must have a unique ID."
        )
        precondition(
            Set(placedItemIDs).count == placedItemIDs.count,
            "An item can belong to at most one section."
        )
        precondition(
            Set(placedItemIDs).isSubset(of: Set(globalIDs)),
            "Every item in a section must also be in the global list."
        )

        self.globalItems = globalItems
        self.sections = sections
    }

    func items(in section: ZoomListSection) -> [ZoomListItem] {
        let itemsByID = Dictionary(
            uniqueKeysWithValues: globalItems.map { ($0.id, $0) }
        )
        return section.itemIDs.compactMap { itemsByID[$0] }
    }

}

extension ZoomListData {
    static let sample: ZoomListData = {
        let inbox = ZoomListItem(title: "Clear the inbox")
        let bookFlights = ZoomListItem(title: "Book flights")
        let fixLogin = ZoomListItem(title: "Fix the login flow")
        let planSprint = ZoomListItem(title: "Plan the next sprint")
        let groceries = ZoomListItem(title: "Pick up groceries")
        let reviewPR = ZoomListItem(title: "Review the pull request")
        let readArticle = ZoomListItem(title: "Read saved article")

        return ZoomListData(
            globalItems: [
                inbox,
                bookFlights,
                fixLogin,
                planSprint,
                groceries,
                reviewPR,
                readArticle,
            ],
            sections: [
                ZoomListSection(
                    title: "Work",
                    itemIDs: [planSprint.id, reviewPR.id, fixLogin.id]
                ),
                ZoomListSection(
                    title: "Personal",
                    itemIDs: [groceries.id, bookFlights.id]
                ),
            ]
        )
    }()
}

// MARK: - View

struct ZoomList: View {
    private enum InteractionOwner {
        case none
        case scrolling
        case pinching
    }

    private enum ScrollID: Hashable {
        case global
        case sectionPager
        case section(ZoomListSection.ID)
    }

    private enum LayoutState {
        case global
        case sections

        var progress: CGFloat {
            switch self {
            case .global: 0
            case .sections: 1
            }
        }
    }

    private enum Tuning {
        static let minimumScaleDelta: CGFloat = 0.01
        static let fullTravelMagnification: CGFloat = 2
        static let momentumProjectionDuration: CGFloat = 0.12
        static let enterSectionsThreshold: CGFloat = 0.62
        static let leaveSectionsThreshold: CGFloat = 0.38
        static let maximumSpringVelocity: CGFloat = 1.25

        static let pinchSpringResponse: CGFloat = 0.14
        static let pinchSpringDamping: CGFloat = 0.92
        static let pinchSpringBlendDuration: CGFloat = 0.08

        static let settlingSpringMass: CGFloat = 1
        static let settlingSpringStiffness: CGFloat = 210
        static let settlingSpringDamping: CGFloat = 24

        static let rowHeight: CGFloat = 58
        static let rowSpacing: CGFloat = 10
        static let horizontalPadding: CGFloat = 16
        static let verticalPadding: CGFloat = 8
    }

    let data: ZoomListData
    let onContinue: () -> Void

    @State private var layoutState: LayoutState = .global
    @State private var transitionProgress: CGFloat = 0
    @State private var showsTransitionLayout = false
    @State private var activeSettleID: UUID?
    @State private var interactionOwner: InteractionOwner = .none
    @State private var activeScrollIDs: Set<ScrollID> = []

    @State private var globalScrollOffset: CGFloat = 0
    @State private var sectionScrollOffsets: [ZoomListSection.ID: CGFloat] = [:]
    @State private var sectionPagerOffset: CGFloat = 0

    init(
        data: ZoomListData = .sample,
        onContinue: @escaping () -> Void = {}
    ) {
        self.data = data
        self.onContinue = onContinue
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .topLeading) {
                Color(uiColor: .systemGroupedBackground)
                    .ignoresSafeArea()

                globalScrollView
                    .allowsHitTesting(
                        layoutState == .global
                            && !showsTransitionLayout
                    )
                    .accessibilityHidden(
                        layoutState != .global || showsTransitionLayout
                    )

                sectionPager(size: geometry.size)
                    .allowsHitTesting(
                        layoutState == .sections
                            && !showsTransitionLayout
                    )
                    .accessibilityHidden(
                        layoutState != .sections || showsTransitionLayout
                    )

                if showsTransitionLayout {
                    transitionLayout(size: geometry.size)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
            .highPriorityGesture(pinchGesture, including: .all)
        }
        .navigationTitle("Zoom List")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaBar(
            edge: .bottom,
            alignment: .center,
            spacing: 0,
            content: makeSafeAreaBarContent
        )
    }

    private func makeSafeAreaBarContent() -> some View {
        HStack(spacing: 12) {
            if layoutState == .sections {
                Button("Continue", action: onContinue)
                    .controlSize(.large)
                    .fontWeight(.medium)
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
                    .buttonSizing(.flexible)
                    .frame(maxWidth: .infinity)
                    .transition(
                        .blurReplace
                            .combined(with: .scale(0.86))
                            .combined(with: .opacity)
                    )
            }

            Circle()
                .fill(.secondary.opacity(0.2))
                .frame(width: 50, height: 50)
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding()
        .animation(
            .spring(response: 0.32, dampingFraction: 0.84),
            value: layoutState
        )
    }

    private var globalScrollView: some View {
        ScrollView(.vertical) {
            LazyVStack(spacing: Tuning.rowSpacing) {
                ForEach(data.globalItems) { item in
                    ZoomListItemCard(item: item)
                        .frame(height: Tuning.rowHeight)
                }
            }
            .padding(.horizontal, Tuning.horizontalPadding)
            .padding(.vertical, Tuning.verticalPadding)
        }
        .scrollIndicators(.hidden)
        .scrollDisabled(scrollingIsLocked)
        .contentMargins(.vertical, 0, for: .scrollContent)
        .opacity(
            !showsTransitionLayout && layoutState == .global ? 1 : 0
        )
        .onScrollGeometryChange(for: CGFloat.self) { geometry in
            geometry.contentOffset.y + geometry.contentInsets.top
        } action: { _, newOffset in
            guard !scrollingIsLocked else { return }
            globalScrollOffset = newOffset
        }
        .onScrollPhaseChange { _, newPhase in
            updateScrollActivity(.global, phase: newPhase)
        }
    }

    private func sectionPager(size: CGSize) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 0) {
                ForEach(data.sections) { section in
                    sectionPage(section, size: size)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollIndicators(.hidden)
        .scrollDisabled(scrollingIsLocked)
        .contentMargins(.horizontal, 0, for: .scrollContent)
        .opacity(
            !showsTransitionLayout && layoutState == .sections ? 1 : 0
        )
        .onScrollGeometryChange(for: CGFloat.self) { geometry in
            geometry.contentOffset.x + geometry.contentInsets.leading
        } action: { _, newOffset in
            guard !scrollingIsLocked else { return }
            sectionPagerOffset = newOffset
        }
        .onScrollPhaseChange { _, newPhase in
            updateScrollActivity(.sectionPager, phase: newPhase)
        }
    }

    private func sectionPage(
        _ section: ZoomListSection,
        size: CGSize
    ) -> some View {
        ScrollView(.vertical) {
            LazyVStack(spacing: Tuning.rowSpacing) {
                ForEach(data.items(in: section)) { item in
                    ZoomListItemCard(item: item)
                        .frame(height: Tuning.rowHeight)
                }
            }
            .padding(.horizontal, Tuning.horizontalPadding)
            .padding(.vertical, Tuning.verticalPadding)
        }
        .scrollIndicators(.hidden)
        .contentMargins(.vertical, 0, for: .scrollContent)
        .onScrollGeometryChange(for: CGFloat.self) { geometry in
            geometry.contentOffset.y + geometry.contentInsets.top
        } action: { _, newOffset in
            guard !scrollingIsLocked else { return }
            sectionScrollOffsets[section.id] = newOffset
        }
        .onScrollPhaseChange { _, newPhase in
            updateScrollActivity(.section(section.id), phase: newPhase)
        }
        .frame(width: size.width, height: size.height)
    }

    private func transitionLayout(size: CGSize) -> some View {
        ZoomTransitionLayout(
            progress: transitionProgress,
            globalScrollOffset: globalScrollOffset,
            sectionScrollOffsets: sectionScrollOffsets,
            sectionPagerOffset: sectionPagerOffset,
            rowHeight: Tuning.rowHeight,
            rowSpacing: Tuning.rowSpacing,
            horizontalPadding: Tuning.horizontalPadding,
            verticalPadding: Tuning.verticalPadding
        ) {
            ForEach(data.globalItems) { item in
                let placement = transitionPlacement(for: item)

                ZoomListItemCard(item: item)
                    .opacity(
                        placement.sectionID == nil
                            ? 1 - clampedProgress(transitionProgress)
                            : 1
                    )
                    .layoutValue(
                        key: ZoomItemPlacementKey.self,
                        value: placement
                    )
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    private func transitionPlacement(
        for item: ZoomListItem
    ) -> ZoomItemPlacement {
        let globalIndex = data.globalItems.firstIndex { $0.id == item.id } ?? 0

        for (pageIndex, section) in data.sections.enumerated() {
            if let rowIndex = section.itemIDs.firstIndex(of: item.id) {
                return ZoomItemPlacement(
                    globalIndex: globalIndex,
                    sectionID: section.id,
                    sectionPageIndex: pageIndex,
                    sectionRowIndex: rowIndex
                )
            }
        }

        return ZoomItemPlacement(globalIndex: globalIndex)
    }

    // This is the original pinch interaction. The custom Layout consumes its
    // progress without changing the gesture curve, thresholds, or spring tuning.
    private var pinchGesture: some Gesture {
        MagnifyGesture(minimumScaleDelta: Tuning.minimumScaleDelta)
            .onChanged { value in
                guard claimPinchInteraction() else { return }

                let newProgress = clampedProgress(
                    layoutState.progress
                        + log(value.magnification) / log(Tuning.fullTravelMagnification)
                )
                let movesAwayFromEndpoint = layoutState == .global
                    ? newProgress > 0
                    : newProgress < 1

                guard showsTransitionLayout || movesAwayFromEndpoint else {
                    return
                }

                beginInteractiveTransition()

                withAnimation(
                    .interactiveSpring(
                        response: Tuning.pinchSpringResponse,
                        dampingFraction: Tuning.pinchSpringDamping,
                        blendDuration: Tuning.pinchSpringBlendDuration
                    )
                ) {
                    transitionProgress = newProgress
                }
            }
            .onEnded { value in
                guard interactionOwner == .pinching else { return }
                guard showsTransitionLayout else {
                    finishInteraction()
                    return
                }

                let fullTravelLog = log(Tuning.fullTravelMagnification)
                let finalProgress = clampedProgress(
                    layoutState.progress
                        + log(value.magnification) / fullTravelLog
                )
                let progressVelocity = value.velocity
                    / (max(value.magnification, 0.01) * fullTravelLog)
                let projectedProgress = finalProgress
                    + (progressVelocity * Tuning.momentumProjectionDuration)
                let completionThreshold = layoutState == .global
                    ? Tuning.enterSectionsThreshold
                    : Tuning.leaveSectionsThreshold
                let destination: LayoutState = projectedProgress >= completionThreshold
                    ? .sections
                    : .global

                settle(to: destination, progressVelocity: progressVelocity)
            }
    }

    private func beginInteractiveTransition() {
        guard !showsTransitionLayout || activeSettleID != nil else { return }

        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            activeSettleID = nil
            showsTransitionLayout = true
        }
    }

    private func settle(
        to newLayout: LayoutState,
        progressVelocity: CGFloat
    ) {
        let targetProgress = newLayout.progress
        let remainingDistance = targetProgress - transitionProgress
        let initialVelocity = remainingDistance == 0
            ? 0
            : min(
                max(progressVelocity / remainingDistance, -Tuning.maximumSpringVelocity),
                Tuning.maximumSpringVelocity
            )
        let settleID = UUID()

        layoutState = newLayout
        activeSettleID = settleID

        withAnimation(
            .interpolatingSpring(
                mass: Tuning.settlingSpringMass,
                stiffness: Tuning.settlingSpringStiffness,
                damping: Tuning.settlingSpringDamping,
                initialVelocity: initialVelocity
            ),
            completionCriteria: .removed
        ) {
            transitionProgress = targetProgress
        } completion: {
            guard activeSettleID == settleID else { return }

            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                activeSettleID = nil
                showsTransitionLayout = false
                interactionOwner = .none
            }
        }
    }

    private var scrollingIsLocked: Bool {
        interactionOwner == .pinching || showsTransitionLayout
    }

    private func claimPinchInteraction() -> Bool {
        guard interactionOwner != .scrolling else { return false }
        guard interactionOwner == .none else { return true }

        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            interactionOwner = .pinching
        }
        return true
    }

    private func finishInteraction() {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            interactionOwner = activeScrollIDs.isEmpty ? .none : .scrolling
        }
    }

    private func updateScrollActivity(
        _ scrollID: ScrollID,
        phase: ScrollPhase
    ) {
        if phase.isScrolling {
            guard interactionOwner != .pinching else { return }
            activeScrollIDs.insert(scrollID)
            interactionOwner = .scrolling
        } else {
            activeScrollIDs.remove(scrollID)
            if activeScrollIDs.isEmpty && interactionOwner == .scrolling {
                interactionOwner = .none
            }
        }
    }

    private func clampedProgress(_ value: CGFloat) -> CGFloat {
        min(max(value, 0), 1)
    }
}

// MARK: - Transition layout

private nonisolated struct ZoomItemPlacement {
    let globalIndex: Int
    let sectionID: ZoomListSection.ID?
    let sectionPageIndex: Int?
    let sectionRowIndex: Int?

    init(
        globalIndex: Int,
        sectionID: ZoomListSection.ID? = nil,
        sectionPageIndex: Int? = nil,
        sectionRowIndex: Int? = nil
    ) {
        self.globalIndex = globalIndex
        self.sectionID = sectionID
        self.sectionPageIndex = sectionPageIndex
        self.sectionRowIndex = sectionRowIndex
    }
}

private nonisolated struct ZoomItemPlacementKey: LayoutValueKey {
    static let defaultValue = ZoomItemPlacement(globalIndex: 0)
}

private struct ZoomTransitionLayout: Layout {
    var progress: CGFloat
    let globalScrollOffset: CGFloat
    let sectionScrollOffsets: [ZoomListSection.ID: CGFloat]
    let sectionPagerOffset: CGFloat
    let rowHeight: CGFloat
    let rowSpacing: CGFloat
    let horizontalPadding: CGFloat
    let verticalPadding: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        let progress = min(max(progress, 0), 1)
        let rowStride = rowHeight + rowSpacing
        let rowWidth = max(0, bounds.width - (horizontalPadding * 2))
        let rowProposal = ProposedViewSize(width: rowWidth, height: rowHeight)

        for subview in subviews {
            let placement = subview[ZoomItemPlacementKey.self]
            let source = CGPoint(
                x: bounds.minX + horizontalPadding,
                y: bounds.minY
                    + verticalPadding
                    + (CGFloat(placement.globalIndex) * rowStride)
                    - globalScrollOffset
            )

            let destination: CGPoint
            if let sectionID = placement.sectionID,
               let pageIndex = placement.sectionPageIndex,
               let rowIndex = placement.sectionRowIndex {
                destination = CGPoint(
                    x: bounds.minX
                        + horizontalPadding
                        + (CGFloat(pageIndex) * bounds.width)
                        - sectionPagerOffset,
                    y: bounds.minY
                        + verticalPadding
                        + (CGFloat(rowIndex) * rowStride)
                        - sectionScrollOffsets[sectionID, default: 0]
                )
            } else {
                destination = source
            }

            subview.place(
                at: CGPoint(
                    x: source.x + ((destination.x - source.x) * progress),
                    y: source.y + ((destination.y - source.y) * progress)
                ),
                anchor: .topLeading,
                proposal: rowProposal
            )
        }
    }
}

private struct ZoomListItemCard: View {
    let item: ZoomListItem

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "circle.fill")
                .font(.system(size: 8))
                .foregroundStyle(.secondary)

            Text(item.title)
                .font(.body.weight(.medium))
                .lineLimit(1)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.background, in: RoundedRectangle(cornerRadius: 14))
        .overlay {
            RoundedRectangle(cornerRadius: 14)
                .stroke(.separator.opacity(0.35), lineWidth: 0.5)
        }
        .shadow(color: .black.opacity(0.06), radius: 5, y: 2)
    }
}

#Preview {
    NavigationStack {
        ZoomList()
    }
}
