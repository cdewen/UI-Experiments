import SwiftUI

private enum AttachmentSide: CaseIterable, Identifiable {
    case left
    case right

    var id: Self { self }
    var direction: CGFloat { self == .left ? -1 : 1 }
    var color: Color { self == .left ? .blue : .red }
}

private struct DragSession {
    let origin: CGSize
    var attachedSide: AttachmentSide?
    var detachedSide: AttachmentSide?
    var reactingSide: AttachmentSide?

    var movingSide: AttachmentSide? {
        attachedSide ?? reactingSide
    }
}

private enum InteractionState {
    case idle(AttachmentSide?)
    case dragging(DragSession)

    var movingSide: AttachmentSide? {
        switch self {
        case let .dragging(session):
            return session.movingSide
        case let .idle(side):
            return side
        }
    }
}

private enum CardMetrics {
    static let cardWidth: CGFloat = 250
    static var cardHeight: CGFloat { cardWidth * 1.5 }
    static let outerRadius: CGFloat = 36
    static let innerPadding: CGFloat = 12

    static var posterWidth: CGFloat { cardWidth - innerPadding * 2 }
    static var posterHeight: CGFloat { cardHeight - innerPadding * 2 }
}

private struct InteractionLayout {
    // The drop-zone fraction runs from 0 at center to 1 at the screen edge.
    private static let dropZoneFraction: CGFloat = 0.4
    private static let dropZoneHysteresis: CGFloat = 18
    private static let detachReleaseInset: CGFloat = 10
    private static let sideCardOffscreenFraction: CGFloat = 0.85

    let size: CGSize

    var leftDropBoundary: CGFloat {
        let halfWidth = size.width / 2
        return halfWidth * (1 - clampedDropZoneFraction)
    }

    var rightDropBoundary: CGFloat {
        size.width - leftDropBoundary
    }

    private var clampedDropZoneFraction: CGFloat {
        min(max(Self.dropZoneFraction, 0), 1)
    }

    func homeOffset(for side: AttachmentSide?) -> CGSize {
        side.map(sideHomeOffset) ?? .zero
    }

    func sideHomeOffset(_ side: AttachmentSide) -> CGSize {
        let distance =
            (size.width / 2)
            + CardMetrics.cardWidth
                * (Self.sideCardOffscreenFraction - 0.5)

        return CGSize(width: side.direction * distance, height: 0)
    }

    func sideOffset(
        _ side: AttachmentSide,
        toward anchor: CGSize,
        progress: CGFloat
    ) -> CGSize {
        let home = sideHomeOffset(side)
        return CGSize(
            width: home.width + (anchor.width - home.width) * progress,
            height: home.height + (anchor.height - home.height) * progress
        )
    }

    func detachBoundary(for side: AttachmentSide) -> CGFloat {
        side == .left
            ? Self.detachReleaseInset
            : size.width - Self.detachReleaseInset
    }

    func hasDetached(_ side: AttachmentSide, at offset: CGSize) -> Bool {
        let x = horizontalPosition(at: offset)
        return side == .left
            ? x >= detachBoundary(for: side)
            : x <= detachBoundary(for: side)
    }

    func hasReattached(_ side: AttachmentSide, at offset: CGSize) -> Bool {
        let x = horizontalPosition(at: offset)
        return side == .left
            ? x <= detachBoundary(for: side) - Self.dropZoneHysteresis
            : x >= detachBoundary(for: side) + Self.dropZoneHysteresis
    }

    func side(at offset: CGSize) -> AttachmentSide? {
        let x = horizontalPosition(at: offset)
        if x <= leftDropBoundary { return .left }
        if x >= rightDropBoundary { return .right }
        return nil
    }

    func reactingSide(
        at offset: CGSize,
        predictedAt predictedOffset: CGSize,
        retaining current: AttachmentSide?
    ) -> AttachmentSide? {
        let actualSide = side(at: offset)

        if let current {
            if isWithinReactionRange(current, at: offset),
               isWithinReactionRange(current, at: predictedOffset) {
                return current
            }
            return actualSide == current ? nil : actualSide
        }

        guard let actualSide,
              isWithinReactionRange(actualSide, at: predictedOffset) else {
            return nil
        }
        return actualSide
    }

    private func horizontalPosition(at offset: CGSize) -> CGFloat {
        (size.width / 2) + offset.width
    }

    private func isWithinReactionRange(
        _ side: AttachmentSide,
        at offset: CGSize
    ) -> Bool {
        let x = horizontalPosition(at: offset)
        return side == .left
            ? x <= leftDropBoundary + Self.dropZoneHysteresis
            : x >= rightDropBoundary - Self.dropZoneHysteresis
    }
}

private struct DropCard: View {
    var color: Color

    var body: some View {
        RoundedRectangle(cornerRadius: CardMetrics.outerRadius)
            .fill(color.opacity(0.3))
            .frame(
                width: CardMetrics.cardWidth,
                height: CardMetrics.cardHeight
            )
            .overlay {
                RoundedRectangle(cornerRadius: CardMetrics.outerRadius)
                    .stroke(color, lineWidth: 2)
            }
    }
}

private struct CenterCard: View {
    var body: some View {
        RoundedRectangle(
            cornerRadius: max(
                CardMetrics.outerRadius - CardMetrics.innerPadding,
                0
            )
        )
        .fill(.primary)
        .frame(
            width: CardMetrics.posterWidth,
            height: CardMetrics.posterHeight
        )
    }
}

private struct SampledSpring<Value: Animatable> {
    let start: Value
    let target: Value
    let velocity: Value
    let startTime: Date
    let duration: TimeInterval
    let bounce: Double

    func sample(at date: Date) -> (value: Value, velocity: Value) {
        let elapsed = max(date.timeIntervalSince(startTime), 0)
        let spring = Spring(duration: duration, bounce: bounce)

        return (
            value: spring.value(
                fromValue: start,
                toValue: target,
                initialVelocity: velocity,
                time: elapsed
            ),
            velocity: spring.velocity(
                fromValue: start,
                toValue: target,
                initialVelocity: velocity,
                time: elapsed
            )
        )
    }
}

private extension SampledSpring where Value == CGFloat {
    static func resting(at value: CGFloat) -> Self {
        Self(
            start: value,
            target: value,
            velocity: 0,
            startTime: .now,
            duration: 1,
            bounce: 0
        )
    }
}

private struct PerSide<Value> {
    var left: Value
    var right: Value

    subscript(side: AttachmentSide) -> Value {
        get { side == .left ? left : right }
        set {
            if side == .left {
                left = newValue
            } else {
                right = newValue
            }
        }
    }
}

// Unlike an implicit CGSize animation, this preserves the release velocity on
// each axis. The card can continue travelling away from its target before the
// spring curves it back, instead of immediately snapping onto a straight line.
struct Dragging: View {
    private static let maximumThrowSpeed: CGFloat = 3_500
    private static let sideReactionDuration: TimeInterval = 0.32

    @State private var interaction: InteractionState = .idle(nil)
    @State private var restingOffset = CGSize.zero
    @State private var settlingMotion: SampledSpring<CGSize>?
    @State private var attachmentMotion = PerSide<SampledSpring<CGFloat>>(
        left: .resting(at: 0),
        right: .resting(at: 0)
    )
    @State private var reactiveAnchor = PerSide<CGSize>(
        left: .zero,
        right: .zero
    )
    @GestureState private var dragTranslation = CGSize.zero

    private func centerOffset(at date: Date) -> CGSize {
        guard case let .dragging(session) = interaction else {
            return settlingMotion?.sample(at: date).value ?? restingOffset
        }

        return session.origin + dragTranslation
    }

    var body: some View {
        GeometryReader { geometry in
            let layout = InteractionLayout(size: geometry.size)

            TimelineView(.animation) { timeline in
                let centerOffset = centerOffset(at: timeline.date)

                ZStack {
                    // Each side card keeps one stable identity through parked,
                    // catching, connected, and returning states.
                    ForEach(AttachmentSide.allCases) { side in
                        DropCard(color: side.color)
                        .offset(
                            layout.sideOffset(
                                side,
                                toward: attachmentAnchor(
                                    for: side,
                                    centerOffset: centerOffset
                                ),
                                progress: attachmentProgress(
                                    for: side,
                                    at: timeline.date
                                )
                            )
                        )
                    }

                    CenterCard()
                        .offset(centerOffset)
                        .gesture(dragGesture(layout: layout))
                        .zIndex(1)
                }
                .frame(width: geometry.size.width, height: geometry.size.height)
                .coordinateSpace(name: "DraggingCanvas")
            }
        }
    }

    private func dragGesture(layout: InteractionLayout) -> some Gesture {
        DragGesture(coordinateSpace: .named("DraggingCanvas"))
            .updating($dragTranslation) { value, translation, _ in
                translation = value.translation
            }
            .onChanged { value in
                updateDrag(value, layout: layout)
            }
            .onEnded { value in
                endDrag(value, layout: layout)
            }
    }

    private func updateDrag(
        _ value: DragGesture.Value,
        layout: InteractionLayout
    ) {
        if case .idle = interaction { beginDrag() }
        guard case var .dragging(session) = interaction else { return }

        let position = session.origin + value.translation
        let predictedPosition = session.origin + value.predictedEndTranslation

        if let attachedSide = session.attachedSide,
           layout.hasDetached(attachedSide, at: position),
           !layout.hasReattached(attachedSide, at: predictedPosition) {
            reactiveAnchor[attachedSide] = position
            session.attachedSide = nil
            session.detachedSide = attachedSide
        }

        if let detachedSide = session.detachedSide,
           layout.hasReattached(detachedSide, at: position)
            || layout.hasReattached(detachedSide, at: predictedPosition) {
            session.attachedSide = detachedSide
            session.detachedSide = nil
        }

        if session.attachedSide == nil {
            let candidate = layout.reactingSide(
                at: position,
                predictedAt: predictedPosition,
                retaining: session.reactingSide
            )
            session.reactingSide = candidate == session.detachedSide
                ? nil
                : candidate
        } else {
            session.reactingSide = nil
        }

        if let reactingSide = session.reactingSide {
            reactiveAnchor[reactingSide] = position
        }

        setInteraction(.dragging(session))
    }

    private func beginDrag() {
        guard case let .idle(attachedSide) = interaction else { return }
        let currentOffset = centerOffset(at: .now)

        var transaction = Transaction(animation: nil)
        transaction.isContinuous = true
        withTransaction(transaction) {
            settlingMotion = nil
            restingOffset = currentOffset
        }

        interaction = .dragging(
            DragSession(
                origin: currentOffset,
                attachedSide: attachedSide,
                detachedSide: nil,
                reactingSide: nil
            )
        )
    }

    private func endDrag(
        _ value: DragGesture.Value,
        layout: InteractionLayout
    ) {
        guard case let .dragging(session) = interaction else { return }

        let releasePosition = session.origin + value.translation
        let predictedPosition = session.origin + value.predictedEndTranslation
        let releaseVelocity = value.velocity.clamped(
            toMaximumSpeed: Self.maximumThrowSpeed
        )

        let originSide = session.attachedSide ?? session.detachedSide
        let destinationSide: AttachmentSide?

        if let originSide,
           let actualSide = layout.side(at: releasePosition),
           actualSide != originSide {
            // The opposite side is reachable only by physically dragging there.
            destinationSide = actualSide
        } else if let originSide,
                  layout.side(at: predictedPosition) == originSide,
                  session.detachedSide == nil {
            destinationSide = originSide
        } else if originSide != nil {
            // A toss from either side resolves to the middle, never across.
            destinationSide = nil
        } else {
            destinationSide = layout.side(at: predictedPosition)
        }

        // Prediction can detach a still-connected pair at finger-up. Preserve
        // the side card's real release point before it begins returning home.
        if let attachedSide = session.attachedSide,
           destinationSide != attachedSide {
            reactiveAnchor[attachedSide] = releasePosition
        }

        let settlingVelocity = combinedVelocity(
            centerVelocity: releaseVelocity,
            releasePosition: releasePosition,
            caughtSide: session.reactingSide,
            destinationSide: destinationSide,
            layout: layout
        ).clamped(toMaximumSpeed: Self.maximumThrowSpeed)

        settle(
            to: destinationSide,
            from: releasePosition,
            velocity: settlingVelocity,
            layout: layout
        )
    }

    // Momentum transfers only when a free side was actively catching the card.
    // A previously docked pair already shares the finger's release velocity.
    private func combinedVelocity(
        centerVelocity: CGSize,
        releasePosition: CGSize,
        caughtSide: AttachmentSide?,
        destinationSide: AttachmentSide?,
        layout: InteractionLayout
    ) -> CGSize {
        guard let caughtSide,
              destinationSide == caughtSide else {
            return centerVelocity
        }

        let sideHome = layout.sideHomeOffset(caughtSide)
        let duration = Self.sideReactionDuration
        let rawSideVelocity = CGSize(
            width: (releasePosition.width - sideHome.width) / duration,
            height: (releasePosition.height - sideHome.height) / duration
        )
        let centerSpeed = hypot(
            centerVelocity.width,
            centerVelocity.height
        )
        let sideVelocity: CGSize

        if centerSpeed > 1 {
            let direction = CGSize(
                width: centerVelocity.width / centerSpeed,
                height: centerVelocity.height / centerSpeed
            )
            let alignedSpeed = max(
                rawSideVelocity.width * direction.width
                    + rawSideVelocity.height * direction.height,
                0
            )
            sideVelocity = CGSize(
                width: direction.width * alignedSpeed,
                height: direction.height * alignedSpeed
            )
        } else {
            sideVelocity = rawSideVelocity
        }

        let sideShare: CGFloat = 0.05
        let centerShare = 1 - sideShare

        return CGSize(
            width:
                centerVelocity.width * centerShare
                + sideVelocity.width * sideShare,
            height:
                centerVelocity.height * centerShare
                + sideVelocity.height * sideShare
        )
    }

    private func settle(
        to destinationSide: AttachmentSide?,
        from releasePosition: CGSize,
        velocity: CGSize,
        layout: InteractionLayout
    ) {
        let target = layout.homeOffset(for: destinationSide)

        // The release becomes one continuous two-dimensional motion. There is
        // no projected scalar velocity and no implicit straight-line tween.
        var transaction = Transaction(animation: nil)
        transaction.isContinuous = true
        withTransaction(transaction) {
            restingOffset = target
            settlingMotion = SampledSpring(
                start: releasePosition,
                target: target,
                velocity: velocity,
                startTime: .now,
                duration: 0.68,
                bounce: 0.28
            )
        }
        setInteraction(.idle(destinationSide))
    }

    private func isConnected(_ side: AttachmentSide) -> Bool {
        switch interaction {
        case let .dragging(session):
            return session.attachedSide == side
        case let .idle(restingSide):
            return restingSide == side
        }
    }

    private func attachmentAnchor(
        for side: AttachmentSide,
        centerOffset: CGSize
    ) -> CGSize {
        isConnected(side) ? centerOffset : reactiveAnchor[side]
    }

    private func setInteraction(_ newInteraction: InteractionState) {
        let movingSideChanged =
            interaction.movingSide != newInteraction.movingSide
        interaction = newInteraction

        guard movingSideChanged else { return }

        let movingSide = newInteraction.movingSide
        let date = Date.now

        for side in AttachmentSide.allCases {
            let sample = attachmentMotion[side].sample(at: date)
            attachmentMotion[side] = SampledSpring(
                start: sample.value,
                target: movingSide == side ? 1 : 0,
                velocity: sample.velocity,
                startTime: date,
                duration: Self.sideReactionDuration,
                bounce: 0.22
            )
        }
    }

    private func attachmentProgress(
        for side: AttachmentSide,
        at date: Date
    ) -> CGFloat {
        attachmentMotion[side].sample(at: date).value
    }
}

private extension CGSize {
    static func + (left: Self, right: Self) -> Self {
        Self(
            width: left.width + right.width,
            height: left.height + right.height
        )
    }

    func clamped(toMaximumSpeed maximumSpeed: CGFloat) -> Self {
        let speed = hypot(width, height)
        guard maximumSpeed > 0, speed > maximumSpeed else { return self }

        let scale = maximumSpeed / speed
        return Self(width: width * scale, height: height * scale)
    }
}

#Preview {
    Dragging()
}
