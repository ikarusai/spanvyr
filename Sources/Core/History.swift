import Foundation

/// Group a pointer gesture into one undo step. Undo, redo and a change of selection end the group.
struct History<Value: Equatable> {
    struct Entry {
        let value: Value
        let title: String
    }
    private(set) var past = [Entry]()
    private(set) var future = [Entry]()
    private var activeKey: String?
    var isGrouping: Bool { activeKey != nil }
    var canUndo: Bool { !past.isEmpty }
    var canRedo: Bool { !future.isEmpty }

    mutating func record(old: Value, action: String, key: String? = nil) {
        future.removeAll(keepingCapacity: true)
        if let key, key == activeKey { return }
        activeKey = key
        past.append(Entry(value: old, title: action))
        if past.count > 60 { past.removeFirst() }
    }

    mutating func finish() { activeKey = nil }

    mutating func undo(current: Value) -> Value? {
        finish()
        guard let previous = past.popLast() else { return nil }
        future.append(Entry(value: current, title: previous.title))
        return previous.value
    }

    mutating func redo(current: Value) -> Value? {
        finish()
        guard let next = future.popLast() else { return nil }
        past.append(Entry(value: current, title: next.title))
        return next.value
    }
}
