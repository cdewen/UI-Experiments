import SwiftUI

struct TabPage: View {
    let tab: TabModel
    var onDeleteTodo: (Todo) -> Void
    var onToggleTodo: (Todo) -> Void

    var body: some View {
        List {
            Section {
                Text(tab.title)
                    .font(.largeTitle)
                    .fontWeight(.black)
                    .foregroundStyle(.primary)
                    .listRowInsets(.init(top: 12, leading: 24, bottom: 16, trailing: 24))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)

                ForEach(tab.todos) { todo in
                    Button {
                        onToggleTodo(todo)
                    } label: {
                        Label {
                            TodoTitle(todo: todo)
                        } icon: {
                            Image(systemName: todo.isCompleted ? "checkmark.circle.fill" : "circle")
                                .fontWeight(.medium)
                                .foregroundStyle(todo.isCompleted ? .orange : .black)
                                .contentTransition(
                                    .symbolEffect(
                                        .replace.magic(fallback: .downUp),
                                        options: .speed(1.5)
                                    )
                                )
                        }
                    }
                    .foregroundStyle(.black)
                    .font(.system(size: 18, weight: .bold))
                    .buttonStyle(.plain)
                    .listRowInsets(.init(top: 0, leading: 24, bottom: 0, trailing: 24))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .swipeActions {
                        Button(role: .destructive) {
                            onDeleteTodo(todo)
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .scrollIndicators(.hidden)
    }
}

private struct TodoTitle: View {
    let todo: Todo

    var body: some View {
        Text(todo.title)
            .foregroundStyle(.primary)
            .opacity(todo.isCompleted ? 0.5 : 1)
            .lineLimit(1)
            .truncationMode(.tail)
            .charcoalStrike(length: todo.title.count, isActive: todo.isCompleted)
    }
}

struct ConcentricPage<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ZStack {
            ConcentricRectangle(corners: .concentric, isUniform: true)
                .fill(.white)
                .ignoresSafeArea()

            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
