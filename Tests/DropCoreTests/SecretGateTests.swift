import Testing
import Foundation
@testable import DropCore

/// The on-device model answers asynchronously. Until it clears an ambiguous clip, the clip is withheld from
/// everything that sends it off the Mac (sync, Handoff, Spotlight, MCP, link preview, scripting).
/// If the check fails or times out the clip stays withheld: fail closed.
@Suite struct SecretGateTests {
    let ambiguous = "Tr0ub4dor&3"
    var rules: CaptureRules { var r = CaptureRules(); r.holdAmbiguous = true; return r }
    func clip(_ s: String, _ r: CaptureRules) -> ClipItem { r.makeItem(from: .init(types: [], string: s))! }

    @Test func ambiguousClipIsHeldAtCaptureBeforeAnyConsumerRuns() {
        let held = clip(ambiguous, rules)
        #expect(held.awaitingCheck == true)
        #expect(held.isWithheld)
        #expect(!held.isSecret)                         // still visible and pasteable on this Mac
        #expect(!SyncCoordinator.syncable(held))
        #expect(clip("Meeting at 3pm", rules).awaitingCheck == nil)
        #expect(clip("[GITHUB_TOKEN]", rules).awaitingCheck == nil)   // rule-flagged secret needs no model
        var off = CaptureRules(); off.holdAmbiguous = false
        #expect(clip(ambiguous, off).awaitingCheck == nil)                        // model off: old behaviour
    }

    @Test func heldClipIsNotSyncedUntilClearedThenIsSynced() async throws {
        let cloud = MemoryCloud(); let a = HistoryStore(), b = HistoryStore()
        var sa = SyncState(), sb = SyncState()
        let item = a.add(clip(ambiguous, rules))
        try await SyncCoordinator.sync(a, state: &sa, transport: cloud)
        try await SyncCoordinator.sync(b, state: &sb, transport: cloud)
        #expect(b.all.isEmpty)
        a.resolveCheck(item.id, verdict: false)
        try await SyncCoordinator.sync(a, state: &sa, transport: cloud)
        try await SyncCoordinator.sync(b, state: &sb, transport: cloud)
        #expect(b.all.map(\.text) == [ambiguous])
    }

    @Test func verdictsResolveAndFailureStaysClosed() {
        let s = HistoryStore()
        let a = s.add(clip(ambiguous, rules)), b = s.add(clip("x7Qp-9Lm2-Vw4n", rules)), c = s.add(clip("Zq8!mWv2Lp", rules))
        s.resolveCheck(a.id, verdict: true)
        s.resolveCheck(b.id, verdict: false)
        s.resolveCheck(c.id, verdict: nil)              // model unavailable, failed or timed out
        #expect(s.item(a.id)?.isSecret == true && s.item(a.id)?.modelFlagged == true && s.item(a.id)?.awaitingCheck == nil)
        #expect(s.item(b.id)?.isWithheld == false)
        #expect(s.item(c.id)?.isWithheld == true && s.item(c.id)?.isSecret == false)
        s.markSecret(c.id, false)                       // "Not a Secret" is the user's verdict and releases it
        #expect(s.item(c.id)?.isWithheld == false)
    }

    @Test func mcpWithholdsHeldClips() throws {
        let s = HistoryStore(); let h = MCPHandler(store: s)
        let item = s.add(clip(ambiguous, rules))
        let search = h.call("search", ["query": "Tr0ub"])
        let searchText = ((search["content"] as! [[String: Any]])[0]["text"] as! String)
        #expect(!searchText.contains(ambiguous))
        let read = h.call("read_item", ["id": item.id.uuidString])
        let readText = ((read["content"] as! [[String: Any]])[0]["text"] as! String)
        #expect(!readText.contains(ambiguous))
    }

    @Test func timeoutReturnsNoVerdict() async {
        let slow = await SecretGate.verdict(within: .milliseconds(50)) {
            try? await Task.sleep(for: .seconds(5)); return false
        }
        #expect(slow == nil)
        let fast = await SecretGate.verdict(within: .seconds(5)) { true }
        #expect(fast == true)
    }
}

/// PR #8: clipper.log must never carry clip text or titles.
@Suite struct DiagLogTests {
    @Test func captureAndPickLinesCarryNoClipContent() {
        let marker = "ZebraMarker-Quartz-417"
        var item = CaptureRules().makeItem(from: .init(types: [], string: "\(marker) and more", sourceBundleID: "com.example.app"))!
        item.customTitle = marker
        for line in [DiagLine.capture(item), DiagLine.pick(item, previousApp: "com.example.app")] {
            #expect(!line.contains(marker))
            #expect(!line.contains("Zebra"))
        }
        #expect(DiagLine.pick(item, previousApp: nil).hasPrefix("pick: text"))
    }

    /// Every diag(...) call in the app must not interpolate clip text or titles. Scans the source so a new log line
    /// that does is caught here rather than in someone's log file.
    @Test func noDiagCallInterpolatesClipContent() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let dir = root.appendingPathComponent("Sources/Clipper")
        let files = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil).filter { $0.pathExtension == "swift" }
        #expect(files.count > 5)
        let banned = try NSRegularExpression(pattern: #"\\\([^)]*\.(title|text|plainText|customTitle|joinedText)\b"#)
        var offenders: [String] = []
        for f in files {
            for (n, line) in try String(contentsOf: f, encoding: .utf8).split(separator: "\n", omittingEmptySubsequences: false).enumerated()
            where line.contains("diag(") {
                let s = String(line)
                if banned.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil { offenders.append("\(f.lastPathComponent):\(n + 1)") }
            }
        }
        #expect(offenders.isEmpty, "diag lines interpolating clip content: \(offenders)")
    }
}
