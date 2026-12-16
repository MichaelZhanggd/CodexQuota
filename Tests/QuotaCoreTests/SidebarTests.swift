import XCTest
@testable import QuotaCore

final class SidebarTests: XCTestCase {
    func testRightDockStaysCenteredAsTargetResizesAndFallsInsideAtScreenEdge() throws {
        let screen = CGRect(x: -1600, y: 0, width: 1600, height: 1000)
        let size = CGSize(width: 296, height: 116)
        let legacy = Data(#"{"edge":"right","offset":16}"#.utf8)
        let normal = CGRect(x: -1500, y: 100, width: 900, height: 600)
        let wide = CGRect(x: -1500, y: 100, width: 1500, height: 800)
        XCTAssertEqual(Attachment.centeredRight.frame(target: normal, size: size, screen: screen),
                       CGRect(x: -592, y: 342, width: 296, height: 116))
        XCTAssertEqual(Attachment.centeredRight.frame(target: wide, size: size, screen: screen),
                       CGRect(x: -304, y: 442, width: 296, height: 116))
        XCTAssertEqual(try JSONDecoder().decode(Attachment.self, from: legacy)
            .frame(target: normal, size: size, screen: screen).maxY, 684)
    }

    func testTimeMarkerIsSeparateFromRemainingQuotaAndExpires() throws {
        let window = try JSONDecoder().decode(QuotaWindow.self, from: Data(
            #"{"usedPercent":26,"windowDurationMins":300,"resetsAt":10000}"#.utf8))
        XCTAssertEqual(window.remainingPercent, 74)
        XCTAssertEqual(window.remainingTimeFraction(at: Date(timeIntervalSince1970: 5500)), 0.25)
        XCTAssertEqual(window.remainingTimeFraction(at: Date(timeIntervalSince1970: -10000)), 1)
        XCTAssertNil(window.remainingTimeFraction(at: Date(timeIntervalSince1970: 10000)))
        let unknown = try JSONDecoder().decode(QuotaWindow.self, from: Data(#"{"usedPercent":0}"#.utf8))
        XCTAssertNil(unknown.remainingTimeFraction(at: Date()))
    }

    func testContextUsesLastTurnNotCumulativeUsageAndRequiresCapacity() throws {
        let json = #"{"tokenUsage":{"last":{"totalTokens":145000},"total":{"totalTokens":2000000},"modelContextWindow":475000}}"#
        let usage = try XCTUnwrap(ContextUsage.notification(Data(json.utf8)))
        XCTAssertEqual(usage.label, "145k / 475k")
        XCTAssertEqual(usage.fraction, 0.305263, accuracy: 0.000001)
        XCTAssertNil(ContextUsage.notification(Data(#"{"tokenUsage":{"last":{"totalTokens":145000}}}"#.utf8)))
        XCTAssertNil(ContextUsage(used: -1, capacity: 400))
        XCTAssertNil(ContextUsage(used: 10, capacity: 0))
        XCTAssertEqual(ContextUsage(used: 451, capacity: 400)?.fraction, 1)
        XCTAssertEqual(ContextUsage(used: 0, capacity: 1000000)?.label, "0 / 1M")
    }

    func testRolloutIgnoresConversationPayloadAndIncompleteLastLine() throws {
        let first = #"{"type":"event_msg","payload":{"type":"token_count","info":{"last_token_usage":{"total_tokens":1050},"model_context_window":475000}}}"#
        let last = #"{"type":"event_msg","payload":{"type":"token_count","info":{"last_token_usage":{"total_tokens":2900},"total_token_usage":{"total_tokens":900000},"model_context_window":475000}}}"#
        let other = #"{"type":"response_item","payload":{"type":"token_count","info":{"last_token_usage":{"total_tokens":23},"model_context_window":100}}}"#
        let data = Data(([first, last, other, "{\"type\":\"event_msg\""].joined(separator: "\n")).utf8)
        XCTAssertEqual(ContextUsage.rolloutTail(data)?.label, "2.9k / 475k")
        XCTAssertNil(ContextUsage.rolloutTail(Data(other.utf8)))
    }

    func testMissingWindowOnLatestTurnDoesNotResurrectAnOldUsage() {
        let previous = #"{"type":"event_msg","payload":{"type":"token_count","info":{"last_token_usage":{"total_tokens":90000},"model_context_window":400000}}}"#
        let current = #"{"type":"event_msg","payload":{"type":"token_count","info":{"last_token_usage":{"total_tokens":3200},"model_context_window":null}}}"#
        XCTAssertNil(ContextUsage.rolloutTail(Data((previous + "\n" + current).utf8)))
    }

    func testLocalFallbackUsesNewestRealRolloutAndNotAnOlderSession() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let event = #"{"type":"event_msg","payload":{"type":"token_count","info":{"last_token_usage":{"total_tokens":4200},"model_context_window":250000}}}"#
        let old = folder.appendingPathComponent("rollout-old.jsonl")
        try Data(event.utf8).write(to: old)
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: 100)], ofItemAtPath: old.path)
        try Data("not a rollout".utf8).write(to: folder.appendingPathComponent("anything.jsonl"))
        XCTAssertEqual(ContextUsage.latest(in: folder)?.label, "4.2k / 250k")
        let new = folder.appendingPathComponent("rollout-new.jsonl")
        try Data("{}".utf8).write(to: new)
        XCTAssertNil(ContextUsage.latest(in: folder))
        try Data((String(repeating: "x", count: 560000) + "\n" + event + "\n").utf8).write(to: new)
        XCTAssertEqual(ContextUsage.latest(in: folder)?.label, "4.2k / 250k")
    }
}
