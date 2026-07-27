import SwiftUI

struct BottomTabsDemo: View {
    @Environment(\.dismiss) private var dismiss
    @State private var selectedIndex = 0

    private let tabs = [
        DemoTab(title: "First"),
        DemoTab(title: "Second"),
        DemoTab(title: "Third"),
        DemoTab(title: "Fourth")
    ]

    var body: some View {
        ZStack {
            ConcentricRectangle(corners: .concentric, isUniform: true)
                .fill(.white)
                .ignoresSafeArea()

            Text(tabs[selectedIndex].title)
                .font(.largeTitle.bold())
                .foregroundStyle(.secondary)
        }
        .overlay(alignment: .topTrailing) {
            Button("Done") { dismiss() }
                .buttonStyle(.bordered)
                .padding()
        }
        .overlay(alignment: .bottom) {
            DemoBottomTabsController(
                tabs: tabs,
                onProgressChange: { progress in
                    selectedIndex = min(
                        max(Int(progress.rounded()), 0),
                        max(tabs.count - 1, 0)
                    )
                }
            )
        }
        .background(.tertiary.opacity(0.4))
        .fontDesign(.rounded)
    }
}

private struct DemoTab: Identifiable {
    let id = UUID()
    let title: String
}

private struct DemoBottomTabsController: View {
    let tabs: [DemoTab]
    var onProgressChange: (CGFloat) -> Void

    var body: some View {
        HStack(spacing: 10) {
            DemoTabStrip(tabs: tabs, onProgressChange: onProgressChange)

            Button(action: {}) {
                Image(systemName: "plus")
                    .font(.title3)
                    .frame(width: 48, height: 48)
                    .background(.orange, in: .circle)
                    .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
        }
        .frame(height: 48)
        .padding(.horizontal, 20)
    }
}

private struct DemoTabStrip: View {
    private let containerPadding: CGFloat = 4

    let tabs: [DemoTab]
    var onProgressChange: (CGFloat) -> Void

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(tabs) { tab in
                    DemoBottomTabItem(tab: tab)
                }
            }
        }
        .frame(maxHeight: .infinity)
        .scrollTargetBehavior(.paging)
        .scrollIndicators(.hidden)
        .onScrollGeometryChange(for: CGFloat.self, of: { geometry in
            let width = geometry.containerSize.width
            guard width > 0 else { return 0 }
            return (geometry.contentOffset.x + geometry.contentInsets.leading) / width
        }, action: { _, progress in
            onProgressChange(progress)
        })
        .padding(containerPadding)
        .glassEffect(
            .clear.tint(Color(red: 193 / 255, green: 193 / 255, blue: 193 / 255, opacity: 0.66)),
            in: .capsule
        )
        .contentShape(.interaction, Capsule())
        .contentShape(.contextMenuPreview, Capsule())
    }
}

private struct DemoBottomTabItem: View {
    let tab: DemoTab

    var body: some View {
        GeometryReader {
            let rect = $0.frame(in: .scrollView(axis: .horizontal))
            let metrics = DemoTabTransitionMetrics(rect: rect)

            Text(tab.title)
                .font(.callout.weight(.medium))
                .foregroundStyle(.black)
                .compositingGroup()
                .blur(radius: metrics.contentOpacity * 10)
                .opacity(1 - metrics.contentOpacity)
                .frame(width: metrics.width, height: rect.height)
                .glassEffect(.regular.tint(.white), in: .capsule)
                .contentShape(.interaction, Capsule())
                .opacity(1 - metrics.containerOpacity)
                .offset(x: metrics.offset)
        }
        .containerRelativeFrame(.horizontal)
        .frame(maxHeight: .infinity)
    }
}

private struct DemoTabTransitionMetrics {
    let width: CGFloat
    let contentOpacity: CGFloat
    let containerOpacity: CGFloat
    let offset: CGFloat

    init(rect: CGRect) {
        let rectWidth = max(rect.width, 1)
        let minX = rect.minX
        let visibleWidth = minX <= 0 ? rectWidth + minX : rectWidth - minX
        let progress = 1 - (visibleWidth / rectWidth).clampedToUnit
        let spacingCompression = -rectWidth / 4.5

        width = max(visibleWidth + (progress * spacingCompression), min(rectWidth, 60))
        contentOpacity = minX < 0
            ? Self.fade(progress, after: 0.35)
            : 1 - Self.fade(abs(progress - 1), after: 0.5)
        containerOpacity = 1 - Self.fade(abs(progress - 1), after: 0.35)
        offset = minX <= 0 ? -minX : rectWidth - minX - width
    }

    private static func fade(_ value: CGFloat, after threshold: CGFloat) -> CGFloat {
        value > threshold ? ((value - threshold) / 0.1).clampedToUnit : 0
    }
}

private extension BinaryFloatingPoint {
    var clampedToUnit: Self {
        max(min(self, 1), 0)
    }
}

#Preview {
    BottomTabsDemo()
}
