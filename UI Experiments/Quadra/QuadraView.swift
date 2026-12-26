import SwiftUI

/// Workout / Diet balance. Tap a title or swipe anywhere to switch.
struct QuadraView: View {
    private let sets: [BalanceSet] = [.workout, .diet]

    @State private var selection = 0
    // The same 0–1 position, kept apart because the title settles faster than the rectangle.
    @State private var headerProgress = 0.0
    @State private var panelProgress = 0.0
    @State private var entrance = 0.0
    /// Finger offset when the current horizontal swipe was recognized.
    @State private var swipeStart: CGFloat?
    @GestureState private var isTouching = false

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            VStack(spacing: 20) {
                MorphingHeader(
                    titles: sets.map(\.title),
                    selection: selection,
                    progress: headerProgress,
                    onSelect: settle
                )
                .overlay(alignment: .leading) { backButton }

                BalancePanel(from: sets[0], to: sets[1], progress: panelProgress, entrance: entrance)

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20)
            .frame(width: proxy.size.width, height: proxy.size.height)
            .contentShape(Rectangle())
            .highPriorityGesture(swipe(width: proxy.size.width))
        }
        .background(Color.white)
        .toolbar(.hidden, for: .navigationBar)
        .preferredColorScheme(.light)
        .sensoryFeedback(.selection, trigger: selection)
        .onChange(of: isTouching) { _, touching in
            // Also covers swipes the system cancels, which never reach onEnded.
            if !touching, swipeStart != nil {
                swipeStart = nil
                settle(on: headerProgress < 0.5 ? 0 : 1)
            }
        }
        .onAppear {
            withAnimation(reduceMotion ? nil : .linear(duration: 1.2)) { entrance = 1 }
        }
    }

    private var backButton: some View {
        Button {
            dismiss()
        } label: {
            Image(systemName: "chevron.left")
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(.black)
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
        .accessibilityLabel("Back")
    }

    private func swipe(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 10)
            .updating($isTouching) { _, touching, _ in touching = true }
            .onChanged { value in
                if swipeStart == nil {
                    guard abs(value.translation.width) > abs(value.translation.height) else { return }
                    swipeStart = value.translation.width
                }
                let progress = position(of: value.translation.width, width: width)
                headerProgress = progress
                panelProgress = progress
            }
            .onEnded { value in
                guard swipeStart != nil else { return }
                let landing = position(of: value.predictedEndTranslation.width, width: width)
                swipeStart = nil
                settle(on: landing < 0.5 ? 0 : 1)
            }
    }

    private func position(of translation: CGFloat, width: CGFloat) -> Double {
        let moved = Double((translation - (swipeStart ?? 0)) / max(width, 1))
        return (Double(selection) - moved).limited(to: 0...1)
    }

    private func settle(on index: Int) {
        selection = index
        withAnimation(.easeOut(duration: 0.28)) { headerProgress = Double(index) }
        withAnimation(.timingCurve(0.25, 0.8, 0.35, 1, duration: 0.8)) { panelProgress = Double(index) }
    }
}

#Preview {
    QuadraView()
}
