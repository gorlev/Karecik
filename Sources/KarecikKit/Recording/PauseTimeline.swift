import CoreMedia

/// Turns capture clock times into movie times by cutting the pauses out.
///
/// It decides by timestamp, not by arrival, so buffers delivered late still land on the right side.
public struct PauseTimeline: Sendable {
    private var pauses: [(start: CMTime, end: CMTime?)] = []
    private var origin: CMTime?

    public init() {}

    public var isPaused: Bool { pauses.last.map { $0.end == nil } ?? false }

    public mutating func start(at time: CMTime) { if origin == nil { origin = time } }
    public var hasStarted: Bool { origin != nil }

    public mutating func pause(at time: CMTime) {
        if !isPaused { pauses.append((time, nil)) }
    }

    public mutating func resume(at time: CMTime) {
        if isPaused { pauses[pauses.count - 1].end = max(time, pauses[pauses.count - 1].start) }
    }

    /// Movie time of a sample. nil before the start and during a pause.
    public func movieTime(_ time: CMTime) -> CMTime? {
        guard let origin, time >= origin else { return nil }
        for pause in pauses where time >= pause.start && pause.end.map({ time < $0 }) ?? true { return nil }
        return time - origin - cut(before: time)
    }

    /// Recorded length up to a moment, which may lie in a pause.
    public func length(at time: CMTime) -> CMTime {
        guard let origin, time > origin else { return .zero }
        let clamped = pauses.last.flatMap { $0.end == nil ? min(time, $0.start) : nil } ?? time
        return max(.zero, clamped - origin - cut(before: clamped))
    }

    private func cut(before time: CMTime) -> CMTime {
        guard let origin else { return .zero }
        return pauses.reduce(.zero) { sum, pause in
            guard let end = pause.end, pause.start < time else { return sum }
            let from = max(pause.start, origin), to = min(end, time)
            return to > from ? sum + (to - from) : sum
        }
    }
}
