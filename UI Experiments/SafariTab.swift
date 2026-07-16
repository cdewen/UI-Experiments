//
//  SafariTab.swift
//  UI Experiments
//
//  Created by Carter Ewen on 6/29/26.
//
import SwiftUI

struct TabModel: Identifiable {
    let id = UUID()
    var title: String
}

struct Demo2: View {
    private static let pagerSpacing: CGFloat = 15
    private static let barHeight: CGFloat = 48
    var onClose: () -> Void = {}

    @State private var pagerPosition: ScrollPosition = .init()
    @State private var pagerContainerSize: CGSize = .zero
    @State private var tabs: [TabModel] = ["Today", "Games", "Apps", "Arcade"].map {
        TabModel(title: $0)
    }
    @State private var draftTitle: String = ""
    @State private var provisionalTabID: UUID?
    @FocusState private var focusedTab: UUID?

    var body: some View {
        NavigationStack {
            ScrollView(.horizontal) {
                LazyHStack(spacing: Self.pagerSpacing) {
                    ForEach(tabs) { tab in
                        ConcentricPage {
                            TabPage(tab: tab)
                        }
                        .containerRelativeFrame(.horizontal)
                    }
                }
            }
            /// WE DONT NEED SCROLL AS THE SCROLL CAN BE DONE BY CUSTOM TAB BAR
            .scrollDisabled(true)
            .scrollIndicators(.hidden)
            .scrollPosition($pagerPosition)
            .onScrollGeometryChange(for: CGSize.self) {
                $0.containerSize
            } action: { _, newValue in
                pagerContainerSize = newValue
            }
            .overlay(alignment: .bottom) {
                customBottomBar()
            }
            .background(.tertiary)
            .toolbarBackground(.hidden, for: .navigationBar)
        }
        .fontDesign(.rounded)
    }

    private func customBottomBar() -> some View {
        HStack(spacing: 10) {
            CustomTabBar(tabIDs: tabs.map(\.id)) {
                ForEach($tabs) { $tab in
                    TabTitleField(
                        tabID: tab.id,
                        title: tab.title,
                        draftTitle: $draftTitle,
                        focusedTab: $focusedTab,
                        onBeginEditing: { beginEditing(tabID: tab.id) },
                        onSubmit: { finishEditing(tabID: tab.id) }
                    )
                    .containerValue(\.tabID, tab.id)
                }
            } menu: { tabID in
                    Button {
                        beginEditing(tabID: tabID)
                    } label: {
                        Label("Rename", systemImage: "pencil")
                    }

                    Button {
                        createList(at: tabID)
                    } label: {
                        Label("New List", systemImage: "plus")
                    }

                    if tabs.count > 1 {
                        Divider()

                        Button(role: .destructive) {
                            removeTab(tabID)
                        } label: {
                            Label("Delete List", systemImage: "trash")
                        }
                    }
            } onProgressChange: { progress in
                let newPagerPos = (pagerContainerSize.width + Self.pagerSpacing) * progress
                pagerPosition.scrollTo(x: newPagerPos)
            }

            Button {
                onClose()
            } label: {
                Image(systemName: "plus")
                    .font(.title3)
                    .frame(width: Self.barHeight, height: Self.barHeight)
                    .background(.tint, in: .circle)
                    .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
        }
        .frame(height: Self.barHeight)
        .padding(.horizontal, 20)
        .padding(.bottom, focusedTab != nil ? 16 : 0)
    }

    private func beginEditing(tabID: UUID) {
        guard let tab = tabs.first(where: { $0.id == tabID }) else { return }

        draftTitle = tab.title
        withAnimation(.smooth(duration: 0.3)) {
            focusedTab = tabID
        }
    }

    private func finishEditing(tabID: UUID) {
        let trimmed = draftTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let index = tabs.firstIndex(where: { $0.id == tabID }) else {
            focusedTab = nil
            return
        }

        if trimmed.isEmpty {
            if provisionalTabID == tabID {
                withAnimation(.smooth(duration: 0.3)) {
                    tabs.removeAll { $0.id == tabID }
                }
                provisionalTabID = nil
            }
        } else {
            tabs[index].title = trimmed
            if provisionalTabID == tabID {
                provisionalTabID = nil
            }
        }

        withAnimation(.smooth(duration: 0.3)) {
            focusedTab = nil
        }
    }

    private func createList(at tabID: UUID) {
        guard let index = tabs.firstIndex(where: { $0.id == tabID }) else { return }

        let newTab = TabModel(title: "")
        draftTitle = ""
        provisionalTabID = newTab.id
        withAnimation(.smooth(duration: 0.3)) {
            tabs.insert(newTab, at: index)
            focusedTab = newTab.id
        }
    }

    private func removeTab(_ tabID: UUID) {
        guard tabs.count > 1 else { return }

        if provisionalTabID == tabID {
            provisionalTabID = nil
        }
        withAnimation(.smooth(duration: 0.3)) {
            tabs.removeAll { $0.id == tabID }
        }
    }
}

private struct TabPage: View {
    let tab: TabModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(tab.title)
                .font(.largeTitle)
                .fontWeight(.bold)
                .foregroundStyle(.primary)

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.horizontal, 24)
        .padding(.top, 12)
    }
}

private struct ConcentricPage<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ZStack {
            ConcentricRectangle(corners: .concentric, isUniform: true)
                .fill(Color(red: 241 / 255, green: 241 / 255, blue: 241 / 255))
                .ignoresSafeArea()

            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

private struct TabTitleField: View {
    let tabID: UUID
    let title: String
    @Binding var draftTitle: String
    @FocusState.Binding var focusedTab: UUID?
    var onBeginEditing: () -> Void
    var onSubmit: () -> Void

    private var isEditing: Bool {
        focusedTab == tabID
    }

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
                Button {
                    draftTitle = ""
                } label: {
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

#Preview {
    Demo2()
}

private extension ContainerValues {
    @Entry var tabID: UUID?
}

struct CustomTabBar<Content: View, MenuContent: View>: View {
    private let containerPadding: CGFloat = 4
    var tabIDs: [UUID]

    @ViewBuilder var tabs: Content
    @ViewBuilder var menu: (UUID) -> MenuContent
    var onProgressChange: (CGFloat) -> ()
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
            let offset = $0.contentOffset.x + $0.contentInsets.leading
            return offset / containerSize
        }, action: { _, newValue in
            guard !tabIDs.isEmpty else { return }
            activeTabIndex = min(max(Int(newValue.rounded()), 0), tabIDs.count - 1)
            onProgressChange(newValue)
        })
        // The inset changes the scroll view's viewport, which is also the paging
        // width used by both the transition geometry and progress calculation.
        .padding(containerPadding)
        .glassEffect(
            .clear.tint(Color(red: 193 / 255, green: 193 / 255, blue: 193 / 255, opacity: 0.66)),
            in: .capsule
        )
        .contentShape(.interaction, Capsule())
        .contentShape(.contextMenuPreview, Capsule())
        .contextMenu {
            if activeTabIndex < tabIDs.count {
                menu(tabIDs[activeTabIndex])
            }
        }
    }
}

fileprivate struct CustomTabItem<Content: View>: View {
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
        let spacingCompression = -rectWidth / 4.5

        // Keep a transitioning pill inside a narrow, padded tab-bar viewport.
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
