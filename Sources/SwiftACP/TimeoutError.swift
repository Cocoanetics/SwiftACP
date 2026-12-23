import Foundation

/// acpx's `TimeoutError`: a step ran past `--timeout`. It reports as `TIMEOUT` (exit 3),
/// and a prompt that ran out of time is never retried.
public struct TimeoutError: Error, LocalizedError, Equatable {
    public let milliseconds: Int

    public init(milliseconds: Int) {
        self.milliseconds = milliseconds
    }

    /// `Timed out after <ms>ms`, in acpx's words.
    public var errorDescription: String? { "Timed out after \(milliseconds)ms" }
}
