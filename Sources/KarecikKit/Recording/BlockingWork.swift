import Foundation
import os

/// Runs work that blocks its thread, such as reading a movie, away from the threads Swift tasks
/// share. There are only as many of those as cores, so a few blocked ones can stop every task.
enum BlockingWork {
    private static let queue = DispatchQueue(label: "karecik.blocking", qos: .userInitiated, attributes: .concurrent)

    /// `work` gets a check that throws once the calling task is cancelled.
    static func run<T: Sendable>(_ work: @escaping @Sendable (_ checkCancellation: () throws -> Void) throws -> T) async throws -> T {
        let isCancelled = OSAllocatedUnfairLock(initialState: false)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { done in
                queue.async {
                    done.resume(with: Result { try work { if isCancelled.withLock({ $0 }) { throw CancellationError() } } })
                }
            }
        } onCancel: {
            isCancelled.withLock { $0 = true }
        }
    }
}
