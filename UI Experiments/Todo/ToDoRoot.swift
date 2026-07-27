//
//  ToDoRoot.swift
//  UI Experiments
//
//  Created by Carter Ewen on 6/29/26.
//
import SwiftUI

struct ToDoRoot: View {
    private static let pagerSpacing: CGFloat = 15
    private static let barHeight: CGFloat = 48
    var onClose: () -> Void = {}

    @State private var pagerPosition: ScrollPosition = .init()
    @State private var pagerContainerSize: CGSize = .zero
    @State private var tabs: [TabModel] = [
        TabModel(title: "Today", todos: ["Review project notes", "Pick up groceries", "Call M"]),
        TabModel(title: "Games", todos: ["Finish daily quest", "Try the new level"]),
        TabModel(title: "Apps", todos: ["Update TestFlight build", "Reply to feedback"]),
        TabModel(title: "Arcade", todos: ["Beat high score", "Browse new releases"])
    ]
    @State private var draftTitle: String = ""
    @State private var provisionalTabID: UUID?
    @FocusState private var focusedTab: UUID?

    var body: some View {
        NavigationStack {
            ScrollView(.horizontal) {
                LazyHStack(spacing: Self.pagerSpacing) {
                    ForEach(tabs) { tab in
                        ConcentricPage {
                            TabPage(tab: tab) { todo in
                                deleteTodo(todo.id, from: tab.id)
                            } onToggleTodo: { todo in
                                toggleTodo(todo.id, from: tab.id)
                            }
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
            .background(.tertiary.opacity(0.4))
            .toolbarBackground(.hidden, for: .navigationBar)
        }
        .fontDesign(.rounded)
    }

    private func customBottomBar() -> some View {
        TodoBottomController(
            tabIDs: tabs.map(\.id),
            barHeight: Self.barHeight,
            tabs: $tabs,
            draftTitle: $draftTitle,
            focusedTab: $focusedTab,
            onSubmit: finishEditing,
            menu: { tabID in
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
            },
            onProgressChange: { progress in
                let newPagerPosition = (pagerContainerSize.width + Self.pagerSpacing) * progress
                pagerPosition.scrollTo(x: newPagerPosition)
            },
            onClose: onClose
        )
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

        let newTab = TabModel(title: "", todos: [])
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

    private func deleteTodo(_ todoID: UUID, from tabID: UUID) {
        guard let tabIndex = tabs.firstIndex(where: { $0.id == tabID }),
              let todoIndex = tabs[tabIndex].todos.firstIndex(where: { $0.id == todoID }) else { return }

        withAnimation(.smooth(duration: 0.3)) {
            _ = tabs[tabIndex].todos.remove(at: todoIndex)
        }
    }

    private func toggleTodo(_ todoID: UUID, from tabID: UUID) {
        guard let tabIndex = tabs.firstIndex(where: { $0.id == tabID }),
              let todoIndex = tabs[tabIndex].todos.firstIndex(where: { $0.id == todoID }) else { return }

        tabs[tabIndex].todos[todoIndex].isCompleted.toggle()
    }
}

#Preview {
    ToDoRoot()
}
