import XCTest

final class CoreTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_796_646_600) // 2026-12-07T12:30:00Z

    private func line(_ id: String, input: Int = 100, output: Int = 50, ago: Double = 60, model: String = "claude-sonnet-5-5", pad: String = "") -> String {
        let ts = ISO8601DateFormatter.string(from: now.addingTimeInterval(-ago), timeZone: .gmt,
                                             formatOptions: [.withInternetDateTime, .withFractionalSeconds])
        return #"{"timestamp":"\#(ts)","requestId":"req_\#(id)","message":{"id":"msg_\#(id)","model":"\#(model)","usage":{"input_tokens":\#(input),"output_tokens":\#(output)}},"note":"\#(pad)"}"# + "\n"
    }

    private func setup() throws -> (root: URL, scanner: () -> Scanner) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let root = dir.appendingPathComponent("projects/p")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let now = self.now
        return (root, { Scanner(roots: [dir.appendingPathComponent("projects")], cacheFile: dir.appendingPathComponent("cache.json"), now: { now }) })
    }

    private func write(_ text: String, _ url: URL) throws { try text.write(to: url, atomically: false, encoding: .utf8) }

    private func append(_ text: String, _ url: URL) throws {
        let h = try FileHandle(forWritingTo: url)
        try h.seekToEnd(); try h.write(contentsOf: Data(text.utf8)); try h.close()
    }

    func testDuplicatesCountedOnce() throws {
        let (root, make) = try setup()
        try write(line("1") + line("1") + line("2"), root.appendingPathComponent("a.jsonl"))
        try write(line("1"), root.appendingPathComponent("b.jsonl"))
        let s = make(); s.scan()
        let today = s.summary().periods["today"]!.usage
        XCTAssertEqual(today.requests, 2)
        XCTAssertEqual(today.total, 300)
    }

    func testHalfLineFinishedNextScanAndCacheDoesNotRecount() throws {
        let (root, make) = try setup()
        let file = root.appendingPathComponent("a.jsonl")
        let second = line("2")
        try write(line("1") + String(second.prefix(20)), file)
        let s = make(); s.scan()
        XCTAssertEqual(s.summary().periods["today"]!.usage.requests, 1)
        try append(String(second.dropFirst(20)), file)
        s.scan()
        XCTAssertEqual(s.summary().periods["today"]!.usage.requests, 2)
        try s.save()
        let again = make(); again.scan()
        XCTAssertEqual(again.summary().periods["today"]!.usage.requests, 2)
    }

    func testPeriodsAndOldDropped() throws {
        let (root, make) = try setup()
        try write(line("1") + line("2", ago: 3 * daySeconds) + line("3", ago: 20 * daySeconds) + line("4", ago: 40 * daySeconds),
                  root.appendingPathComponent("a.jsonl"))
        let s = make(); s.scan()
        let p = s.summary().periods
        XCTAssertEqual([p["today"]!.usage.requests, p["week"]!.usage.requests, p["month"]!.usage.requests], [1, 2, 3])
    }

    func testLongLineAcrossChunksWithTurkishLetters() throws {
        let (root, make) = try setup()
        let file = root.appendingPathComponent("a.jsonl")
        try write(line("1", pad: String(repeating: "ğ", count: 1_300_000)) + line("2"), file)
        let s = make(); s.scan()
        XCTAssertEqual(s.summary().periods["today"]!.usage.requests, 2)
        XCTAssertEqual(Array(s.state.files.values), [Int64(try Data(contentsOf: file).count)])
    }

    func testModelsSortedByTokensAndSevenDays() throws {
        let (root, make) = try setup()
        try write(line("1", input: 10, model: "claude-opus-5-5") + line("2", input: 900, model: "claude-yeni-9") + line("3", ago: 2 * daySeconds),
                  root.appendingPathComponent("a.jsonl"))
        let s = make(); s.scan()
        let summary = s.summary()
        XCTAssertEqual(summary.periods["today"]!.models.map(\.model), ["claude-yeni-9", "claude-opus-5-5"])
        XCTAssertEqual(summary.days.count, 7)
        XCTAssertEqual(summary.days.map(\.total).reduce(0, +), 60 + 950 + 150)
    }

    func testAppendWhileScanningCountsEachOnce() throws {
        let (root, make) = try setup()
        let file = root.appendingPathComponent("a.jsonl")
        try write("", file)
        let text = (0..<3000).map { line("w\($0)") }.joined()
        let bytes = Array(text.utf8)
        let s = make()
        var pos = 0
        while pos < bytes.count {
            let size = Int.random(in: 1...4000)
            let end = min(bytes.count, pos + size)
            let h = try FileHandle(forWritingTo: file)
            try h.seekToEnd(); try h.write(contentsOf: Data(bytes[pos..<end])); try h.close()
            pos = end
            s.scan()
        }
        s.scan()
        XCTAssertEqual(s.summary().periods["today"]!.usage.requests, 3000)
    }

    func testLimitsAndPace() throws {
        let body = #"{"seven_day":{"used_percentage":12},"five_hour":{"used_percentage":140,"resets_at":\#(now.timeIntervalSince1970 + 60)},"x":{"used_percentage":true}}"#
        let w = Limits.parse(Data(body.utf8), now: now)
        XCTAssertEqual(w.map(\.key), ["five_hour", "seven_day"])
        XCTAssertEqual(w[0].percent, 100)
        XCTAssertEqual(w[0].remaining, 0)
        let expired = #"{"five_hour":{"used_percentage":5,"resets_at":\#(now.timeIntervalSince1970 - 60)}}"#
        XCTAssertTrue(Limits.parse(Data(expired.utf8), now: now).isEmpty)

        // Haftanın yarısında %80 kullanılmış: limit yenilenmeden biter.
        let week = LimitWindow(key: "seven_day", percent: 80, resetsAt: now.addingTimeInterval(3.5 * daySeconds))
        let short = Pace(window: week, at: now, now: now)
        XCTAssertEqual(short.state, .short)
        XCTAssertEqual(Pace.span(short.early), "3 gün")
        XCTAssertEqual(short.cut, 75)
        XCTAssertEqual(Pace(window: LimitWindow(key: "seven_day", percent: 20, resetsAt: week.resetsAt), at: now, now: now).state, .enough)
        XCTAssertEqual(Pace(window: LimitWindow(key: "seven_day", percent: 100, resetsAt: week.resetsAt), at: now, now: now).state, .done)
        XCTAssertEqual(Pace(window: LimitWindow(key: "seven_day", percent: 5, resetsAt: now.addingTimeInterval(6.8 * daySeconds)), at: now, now: now).state, .unknown)
    }

    func testFableChatsCountsRecentFableSessionsOnly() throws {
        let (root, make) = try setup()
        // a: şu an Fable · b: Fable'dan Sonnet'e geçmiş · c: Fable ama 20 dk önce · d: Fable, yeni (alt ajan)
        try write(line("a1", ago: 30, model: "claude-fable-5-2"), root.appendingPathComponent("a.jsonl"))
        try write(line("b1", ago: 120, model: "claude-fable-5-2") + line("b2", ago: 60), root.appendingPathComponent("b.jsonl"))
        try write(line("c1", ago: 20 * 60, model: "claude-fable-5-2"), root.appendingPathComponent("c.jsonl"))
        let s = make(); s.scan()
        XCTAssertEqual(s.summary().fableChats, 1)
        try FileManager.default.createDirectory(at: root.appendingPathComponent("x/subagents"), withIntermediateDirectories: true)
        try write(line("d1", ago: 5, model: "claude-fable-5-2-20261101"), root.appendingPathComponent("x/subagents/d.jsonl"))
        s.scan()
        XCTAssertEqual(s.summary().fableChats, 2)
        // Sohbet Sonnet'e geçince sayılmaz.
        try append(line("a2", ago: 1), root.appendingPathComponent("a.jsonl"))
        s.scan()
        XCTAssertEqual(s.summary().fableChats, 1)
    }

    func testAlertThresholds() {
        // Kullanılan %65'ten itibaren sarı, %85'ten itibaren kırmızı (bakiye %35 ve %15).
        XCTAssertEqual(Alert(remaining: nil), .none)
        XCTAssertEqual(Alert(remaining: 52), .none)
        XCTAssertEqual(Alert(remaining: 36), .none)
        XCTAssertEqual(Alert(remaining: 35), .warn)
        XCTAssertEqual(Alert(remaining: 16), .warn)
        XCTAssertEqual(Alert(remaining: 15), .bad)
        XCTAssertEqual(Alert(remaining: 0), .bad)
    }

    func testTimeParsing() {
        XCTAssertEqual(Scanner.parseTime("2026-12-08T03:31:16.577Z")!, 1_796_700_676.577, accuracy: 0.0005)
        XCTAssertEqual(Scanner.parseTime("2026-12-08T03:31:16Z")!, 1_796_700_676, accuracy: 0.0005)
        XCTAssertEqual(Scanner.parseTime("2026-12-08T06:31:16.5+03:00")!, 1_796_700_676.5, accuracy: 0.0005)
        XCTAssertNil(Scanner.parseTime("bozuk"))
    }

    /// Gerçek kayıtlarla hız: LIMITJAR_BENCH=1 ile çalışır, kayıtları yalnız okur.
    func testRealLogsSpeed() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["LIMITJAR_BENCH"] == "1")
        let home = URL(fileURLWithPath: NSHomeDirectory())
        let cache = FileManager.default.temporaryDirectory.appendingPathComponent("bench-\(UUID().uuidString).json")
        let roots = [home.appendingPathComponent(".claude/projects")]
        var t = Date()
        let s = Scanner(roots: roots, cacheFile: cache); s.scan()
        let cold = Date().timeIntervalSince(t)
        t = Date(); s.scan()
        let warm = Date().timeIntervalSince(t)
        t = Date(); try s.save()
        let save = Date().timeIntervalSince(t)
        t = Date(); let reopened = Scanner(roots: roots, cacheFile: cache); reopened.scan()
        let reopen = Date().timeIntervalSince(t)
        t = Date(); let summary = s.summary()
        let sum = Date().timeIntervalSince(t)
        print(String(format: "BENCH ilk tarama %.2f sn · sonraki %.0f ms · kaydetme %.0f ms · önbellekle açılış %.0f ms · özet %.1f ms · bugün %d token, ay %d istek",
                     cold, warm * 1000, save * 1000, reopen * 1000, sum * 1000,
                     summary.periods["today"]!.usage.total, summary.periods["month"]!.usage.requests))
        var lines = ["today", "last5h", "week", "month"].map { k -> String in
            let p = summary.periods[k]!
            return "\(k) \(p.usage.total) \(p.usage.requests) " + p.models.map { "\($0.model):\($0.usage.total)" }.joined(separator: " ")
        }
        lines.append("days " + summary.days.map { String($0.total) }.joined(separator: " "))
        try lines.joined(separator: "\n").appending("\n").write(toFile: "/tmp/limitjar-swift-sum.txt", atomically: true, encoding: .utf8)
    }
}
