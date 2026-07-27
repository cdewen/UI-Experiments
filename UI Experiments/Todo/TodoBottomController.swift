import SwiftUI

struct TodoBottomController<MenuContent: View>: View {
    let tabIDs: [UUID]
    let barHeight: CGFloat
    @Binding var tabs: [TabModel]
    @Binding var draftTitle: String
    @FocusState.Binding var focusedTab: UUID?
    var onSubmit: (UUID) -> Void
    @ViewBuilder var menu: (UUID) -> MenuContent
    var onProgressChange: (CGFloat) -> Void
    var onClose: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            CustomTabBar(
                tabIDs: tabIDs,
                tabs: {
                ForEach($tabs) { $tab in
                    TabTitleField(
                        tabID: tab.id,
                        title: tab.title,
                        draftTitle: $draftTitle,
                        focusedTab: $focusedTab,
                        onSubmit: { onSubmit(tab.id) }
                    )
                    .containerValue(\.tabID, tab.id)
                }
                },
                menu: menu,
                onProgressChange: onProgressChange
            )

            Button(action: onClose) {
                Image(systemName: "plus")
                    .font(.title3)
                    .frame(width: barHeight, height: barHeight)
                    .background(.orange, in: .circle)
                    .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
        }
        .frame(height: barHeight)
        .padding(.horizontal, 20)
        .padding(.bottom, focusedTab != nil ? 16 : 0)
    }
}

private struct TabTitleField: View {
    let tabID: UUID
    let title: String
    @Binding var draftTitle: String
    @FocusState.Binding var focusedTab: UUID?
    var onSubmit: () -> Void

    private var isEditing: Bool { focusedTab == tabID }

    var body: some View {
        HStack(spacing: 8) {
            TextField("Tab name", text: isEditing ? $draftTitle : .constant(title))
                .textFieldStyle(.plain)
                .focused($focusedTab, equals: tabID)
                .submitLabel(.done)
                .onSubmit(onSubmit)
                .multilineTextAlignment(isEditing ? .leading : .center)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity)
                .layoutPriority(1)
                .allowsHitTesting(isEditing)

            if isEditing && !draftTitle.isEmpty {
                Button { draftTitle = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                        .frame(width: 20, height: 20)
                }
                .buttonStyle(.plain)
                .fixedSize()
            }
        }
        .font(.callout)
        .fontWeight(.medium)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .contentShape(.rect)
    }
}

private extension ContainerValues {
    @Entry var tabID: UUID?
}

private struct CustomTabBar<Content: View, MenuContent: View>: View {
    private let containerPadding: CGFloat = 4
    var tabIDs: [UUID]
    @ViewBuilder var tabs: Content
    @ViewBuilder var menu: (UUID) -> MenuContent
    var onProgressChange: (CGFloat) -> Void
    @State private var activeTabIndex = 0

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                Group(subviews: tabs) { subviews in
                    ForEach(subviews.startIndex..<subviews.endIndex, id: \.self) { index in
                        let subview = subviews[index]
                        if subview.containerValues.tabID != nil {
                            CustomTabItem(content: { subview })
                        }
                    }
                }
            }
        }
        .frame(maxHeight: .infinity)
        .scrollTargetBehavior(.paging)
        .scrollIndicators(.hidden)
        .onScrollGeometryChange(for: CGFloat.self, of: {
            let containerSize = $0.containerSize.width
            guard containerSize > 0 else { return 0 }
            return ($0.contentOffset.x + $0.contentInsets.leading) / containerSize
        }, action: { _, newValue in
            guard !tabIDs.isEmpty else { return }
            activeTabIndex = min(max(Int(newValue.rounded()), 0), tabIDs.count - 1)
            onProgressChange(newValue)
        })
        .padding(containerPadding)
        .glassEffect(
            .clear.tint(Color(red: 193 / 255, green: 193 / 255, blue: 193 / 255, opacity: 0.66)),
            in: .capsule
        )
        .contentShape(.interaction, Capsule())
        .contentShape(.contextMenuPreview, Capsule())
        .contextMenu {
            if activeTabIndex < tabIDs.count { menu(tabIDs[activeTabIndex]) }
        }
    }
}

private struct CustomTabItem<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        GeometryReader {
            let rect = $0.frame(in: .scrollView(axis: .horizontal))
            let metrics = TabTransitionMetrics(rect: rect)
            content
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

private struct TabTransitionMetrics {
    let width: CGFloat
    let contentOpacity: CGFloat
    let containerOpacity: CGFloat
    let offset: CGFloat

    init(rect: CGRect) {
        let rectWidth = max(rect.width, 1)
        let minX = rect.minX
        let visibleWidth = minX <= 0 ? rectWidth + minX : rectWidth - minX
        let progress = 1 - (visibleWidth / rectWidth).clampedToUnit
        width = max(visibleWidth - (progress * rectWidth / 4.5), min(rectWidth, 60))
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
    var clampedToUnit: Self { max(min(self, 1), 0) }
}
