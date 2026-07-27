import Foundation

struct Todo: Identifiable {
    let id = UUID()
    var title: String
    var isCompleted = false
}

struct TabModel: Identifiable {
    let id = UUID()
    var title: String
    var todos: [Todo]

    init(title: String, todos: [String]) {
        self.title = title
        self.todos = todos.map { Todo(title: $0) }
    }
}
