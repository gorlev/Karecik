import Foundation

/// Undo and redo of whole values. Quick repeats of one change (nudging, dragging a slider) merge
/// into a single step.
public struct History<Value> {
    private struct Step { var value: Value; var name: String }
    private var past: [Step] = []
    private var future: [Step] = []
    private var lastKey: String?
    private var lastTime = Date.distantPast
    private let limit: Int
    private let window: TimeInterval

    public init(limit: Int = 100, coalescing window: TimeInterval = 0.8) {
        self.limit = limit; self.window = window
    }

    public var undoName: String? { past.last?.name }
    public var redoName: String? { future.last?.name }

    /// Call with the value as it was before the change. Changes with the same `key` in quick
    /// succession keep only the first value.
    public mutating func record(_ before: Value, name: String, key: String? = nil, at time: Date = Date()) {
        defer { lastKey = key; lastTime = time }
        if let key, key == lastKey, time.timeIntervalSince(lastTime) < window, !past.isEmpty { return }
        past.append(Step(value: before, name: name))
        if past.count > limit { past.removeFirst() }
        future.removeAll()
    }

    public mutating func undo(from current: Value) -> Value? {
        lastKey = nil
        guard let step = past.popLast() else { return nil }
        future.append(Step(value: current, name: step.name))
        return step.value
    }

    public mutating func redo(from current: Value) -> Value? {
        lastKey = nil
        guard let step = future.popLast() else { return nil }
        past.append(Step(value: current, name: step.name))
        return step.value
    }
}
