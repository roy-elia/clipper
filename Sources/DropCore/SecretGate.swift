import Foundation

/// Bounds the on-device secret check. A clip that gets no answer in time stays withheld (fail closed).
public enum SecretGate {
    public static let defaultTimeout: Duration = .seconds(10)

    /// Runs `check` and returns its verdict, or nil if it has not answered within `timeout`. Returns on time even
    /// when `check` ignores cancellation.
    public static func verdict(within timeout: Duration = defaultTimeout, _ check: @escaping @Sendable () async -> Bool?) async -> Bool? {
        let once = Once()
        return await withCheckedContinuation { (c: CheckedContinuation<Bool?, Never>) in
            let work = Task { let v = await check(); if once.claim() { c.resume(returning: v) } }
            Task { try? await Task.sleep(for: timeout); if once.claim() { work.cancel(); c.resume(returning: nil) } }
        }
    }

    private final class Once: @unchecked Sendable {
        private let lock = NSLock(); private var done = false
        func claim() -> Bool { lock.withLock { if done { return false }; done = true; return true } }
    }
}

/// Lines Clipper writes to clipper.log. They name kinds, apps and counts, never clip text or titles.
public enum DiagLine {
    public static func capture(_ i: ClipItem) -> String {
        let what = i.isSecret ? "secret" : i.awaitingCheck == true ? "held for check" : "\(i.title.count) chars"
        return "capture: \(i.kind.rawValue) from \(i.sourceBundleID ?? "?") \(what)"
    }
    public static func pick(_ i: ClipItem, previousApp: String?) -> String {
        "pick: \(i.kind.rawValue) previousApp=\(previousApp ?? "nil")"
    }
}
