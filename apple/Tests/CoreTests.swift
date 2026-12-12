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

    func testLimitWeekPeriodOnlyWhenResetKnown() throws {
        let (root, make) = try setup()
        try write(line("1"), root.appendingPathComponent("a.jsonl"))
        let s = make(); s.scan()
        XCTAssertNil(s.summary().periods["reset"])
        let week = s.summary(weekStart: now.addingTimeInterval(-3 * 86400)).periods["reset"]
        XCTAssertEqual(week?.usage.requests, 1)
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
        XCTAssertEqual(Pace.span(short.early), L("3 gün", "3 days"))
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

    // MARK: Codex

    /// Gerçek Codex biçiminde 5 satır (zstd -19 ile sıkıştırılmış): oturum, model,
    /// iki yanıt ve aynı yanıtın tekrarı. Zamanlar `now`a göre (12:20 ve 12:25).
    private static let codexZst = Data(base64Encoded: "KLUv/WQQBeUKADbTOR1gTR5DiMMmW9NEHSWxSgVqEMxfHtIUNAIVQcYABi8AMgAwAPvgTtg+R6PE1UXrvmWbFLq3L9uukl+0CmYOMDNmplKiwIpKyqJYLdsq3XtL+DsJzp0W3VO6mHA67aAMl+1nP1pF6soSWMpXxrKN/aj8j/RPyrTZOJ8Az7NVvgDCLNqEWBbNNF3ba3ckjZOwqYs20o8y/lDC2Ppds+h5d3HRwwvxeoca2usG45hFzJzY+jt1NiOKCWqpwiqsFaMz17P4YGBOSb1JmXY2DNayHAqJ7bvm396N9zsTygahb0LIIg6oAdufAS8ggCIxsvXiFFpQ3KNJ6Mxqz9jYIQ/mMZUpZ2nSGzWcQqCefp8duAkvT+PoX3BhLKgFlAaesFBze7bPSrNUaElHFEAWbhx5+tblyoWNhICmv6MGawLpYknXRNIAvOOqJPcshkxUCWgGwCN1t6zIltlwBlMHFR8=")!
    private static let codexPlain = #"""
{"timestamp":"2026-12-07T12:00:00.000Z","type":"session_meta","payload":{"id":"S1","cwd":"/tmp"}}
{"timestamp":"2026-12-07T12:00:01.000Z","type":"turn_context","payload":{"turn_id":"t1","model":"gpt-5.6-sol"}}
{"timestamp":"2026-12-07T12:20:00.000Z","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":1000,"cached_input_tokens":800,"output_tokens":50,"total_tokens":1050},"last_token_usage":{"input_tokens":1000,"cached_input_tokens":800,"output_tokens":50,"total_tokens":1050}},"rate_limits":{"limit_id":"codex","primary":{"used_percent":32.0,"window_minutes":300,"resets_at":1796653800},"secondary":{"used_percent":21.0,"window_minutes":10080,"resets_at":1796905800}}}}
{"timestamp":"2026-12-07T12:20:00.500Z","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":1000,"cached_input_tokens":800,"output_tokens":50,"total_tokens":1050},"last_token_usage":{"input_tokens":1000,"cached_input_tokens":800,"output_tokens":50,"total_tokens":1050}},"rate_limits":null}}
{"timestamp":"2026-12-07T12:25:00.000Z","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":1500,"cached_input_tokens":800,"output_tokens":70,"total_tokens":1570},"last_token_usage":{"input_tokens":500,"cached_input_tokens":0,"output_tokens":20,"total_tokens":520}},"rate_limits":{"limit_id":"codex","primary":{"used_percent":40.0,"window_minutes":300,"resets_at":1796653800},"secondary":{"used_percent":22.0,"window_minutes":10080,"resets_at":1796905800}}}}
"""#

    private func codexSetup() throws -> (root: URL, scanner: () -> Scanner) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let root = dir.appendingPathComponent("sessions/2026/12/07")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let now = self.now
        return (root, { Scanner(roots: [dir.appendingPathComponent("sessions")], format: .codex,
                                cacheFile: dir.appendingPathComponent("codex.json"), now: { now }) })
    }

    func testCodexCompressedLogTokensModelAndLimits() throws {
        let (root, make) = try codexSetup()
        try Self.codexZst.write(to: root.appendingPathComponent("rollout-a.jsonl.zst"))
        let s = make(); s.scan()
        let today = s.summary().periods["today"]!
        XCTAssertEqual(today.usage.requests, 2)                  // tekrar eden yanıt bir kez
        XCTAssertEqual(today.usage.total, 1570)
        XCTAssertEqual(today.usage.read, 800)                    // önbellekten okunan girdi ayrı
        XCTAssertEqual(today.models.map(\.model), ["gpt-5.6-sol"])
        XCTAssertEqual(s.state.rate?.windows.first?.used, 40)    // en son bildirilen limit

        let limits = Limits(codex: s.state.rate, now: now)
        XCTAssertEqual(limits.windows.map(\.key), ["five_hour", "seven_day"])
        XCTAssertEqual(limits.main?.remaining, 60)
        XCTAssertEqual(limits.main?.title, L("Codex 5 saatlik", "Codex 5-hour"))
        XCTAssertTrue(Limits(codex: s.state.rate, now: now.addingTimeInterval(4 * daySeconds)).windows.isEmpty)

        // Aynı oturumun sıkıştırılmamış kopyası ve önbellekten açılış: yeniden sayılmaz.
        try write(Self.codexPlain, root.appendingPathComponent("rollout-a.jsonl"))
        s.scan()
        XCTAssertEqual(s.summary().periods["today"]!.usage.requests, 2)
        try s.save()
        let again = make(); again.scan()
        XCTAssertEqual(again.summary().periods["today"]!.usage.total, 1570)
        XCTAssertEqual(again.state.rate?.windows.first?.used, 40)
    }

    func testCodexHalfWrittenCompressedFileIsSafe() throws {
        let (root, make) = try codexSetup()
        let file = root.appendingPathComponent("rollout-b.jsonl.zst")
        try Self.codexZst.prefix(Self.codexZst.count - 40).write(to: file)
        let s = make(); s.scan()
        XCTAssertLessThanOrEqual(s.summary().periods["today"]!.usage.requests, 2)
        try Self.codexZst.write(to: file)   // Codex yazmayı bitirdi
        s.scan()
        XCTAssertEqual(s.summary().periods["today"]!.usage.requests, 2)
    }

    /// Gerçek ~/.codex kayıtlarıyla deneme (yalnız TEST_RUNNER_LIMITJAR_CODEX=1 ile çalıştırılınca).
    func testRealCodexLogs() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["LIMITJAR_CODEX"] == "1")
        let home = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex")
        let s = Scanner(roots: [home.appendingPathComponent("sessions"), home.appendingPathComponent("archived_sessions")], format: .codex)
        let start = Date(); s.scan(); let took = Date().timeIntervalSince(start)
        let m = s.summary().periods["month"]!
        let text = "sure \(took)\nistek \(m.usage.requests)\ntoplam \(m.usage.total)\n" +
            m.models.map { "\($0.model) \($0.usage.total)" }.joined(separator: "\n") + "\nlimit \(String(describing: s.state.rate))\n"
        try text.write(toFile: "/tmp/limitjar-codex.txt", atomically: true, encoding: .utf8)
    }

    func testMainIsTightestWindow() {
        let reset = now.addingTimeInterval(3600).timeIntervalSince1970
        let json = #"{"five_hour":{"used_percentage":20,"resets_at":\#(reset)},"seven_day":{"used_percentage":95,"resets_at":\#(reset + 86400)}}"#
        let limits = Limits(windows: Limits.parse(Data(json.utf8), now: now))
        XCTAssertEqual(limits.main?.key, "seven_day")            // haftalık %95, 5 saatlik %20: üst bar haftalığı gösterir
        let even = #"{"five_hour":{"used_percentage":50,"resets_at":\#(reset)},"seven_day":{"used_percentage":50,"resets_at":\#(reset + 86400)}}"#
        XCTAssertEqual(Limits(windows: Limits.parse(Data(even.utf8), now: now)).main?.key, "five_hour")
    }

    func testNotifyThresholdsOncePerPeriod() {
        let reset = now.addingTimeInterval(3 * daySeconds)
        var state = NotifyState()
        let w = { (p: Double) in [LimitWindow(key: "seven_day", percent: p, resetsAt: reset)] }
        let quiet = NotifySettings(pace: false)
        XCTAssertTrue(Notify.check(w(40), at: now, now: now, settings: quiet, state: &state).isEmpty)
        XCTAssertEqual(Notify.check(w(66), at: now, now: now, settings: quiet, state: &state).count, 1)   // %65
        XCTAssertTrue(Notify.check(w(70), at: now, now: now, settings: quiet, state: &state).isEmpty)       // tekrar yok
        let e = Notify.check(w(90), at: now, now: now, settings: quiet, state: &state)
        XCTAssertEqual(e.map(\.id), ["level.Claude.seven_day.\(Int(reset.timeIntervalSince1970)).85"])
        XCTAssertTrue(Notify.check(w(95), at: now, now: now, settings: quiet, state: &state).isEmpty)

        // %40'tan %90'a birden: yalnız %85 uyarısı.
        var jump = NotifyState()
        XCTAssertEqual(Notify.check(w(90), at: now, now: now, settings: quiet, state: &jump).count, 1)
        // Kapalıyken hiç uyarı yok ama durum yine kaydedilir (açınca eskiler gelmez).
        var off = NotifyState()
        XCTAssertTrue(Notify.check(w(90), at: now, now: now, settings: NotifySettings(on: false), state: &off).isEmpty)
        XCTAssertEqual(off.levels.values.first, 85)
    }

    func testNotifyPaceAndReset() {
        // Haftanın yarısında %80: bu hızla yetmez.
        let reset = now.addingTimeInterval(3.5 * daySeconds)
        var state = NotifyState()
        let w = [LimitWindow(key: "seven_day", percent: 80, resetsAt: reset)]
        let settings = NotifySettings(at65: false, at85: false, reset: true)
        let first = Notify.check(w, at: now, now: now, settings: settings, state: &state)
        XCTAssertEqual(first.count, 1)
        XCTAssertTrue(first[0].id.hasPrefix("pace."))
        XCTAssertTrue(Notify.check(w, at: now, now: now, settings: settings, state: &state).isEmpty)
        // Eski veriyle hız uyarısı verilmez.
        var stale = NotifyState()
        XCTAssertTrue(Notify.check(w, at: now.addingTimeInterval(-2 * 3600), now: now, settings: settings, state: &stale).isEmpty)
        // Yenilenme anı geçince bir kez "yenilendi"; Mac günlerce kapalı kaldıysa hiç.
        let later = reset.addingTimeInterval(60)
        XCTAssertEqual(Notify.check([], at: nil, now: later, settings: settings, state: &state).map { $0.id.hasPrefix("reset.") }, [true])
        XCTAssertTrue(Notify.check([], at: nil, now: later, settings: settings, state: &state).isEmpty)
        XCTAssertTrue(Notify.check([], at: nil, now: reset.addingTimeInterval(2 * daySeconds), settings: settings, state: &stale).isEmpty)
    }

    func testWeekHistoryKeepsOnePointPerHour() {
        let t = 3600.0 * 500_000
        let reset = Date(timeIntervalSince1970: t + 3 * 86400)
        let window = { (p: Double) in LimitWindow(key: "seven_day", percent: p, resetsAt: reset) }
        var points = History.add([], window: window(10), at: Date(timeIntervalSince1970: t + 60))
        points = History.add(points, window: window(12), at: Date(timeIntervalSince1970: t + 900))
        XCTAssertEqual(points.map(\.used), [12])
        points = History.add(points, window: window(20), at: Date(timeIntervalSince1970: t + 3700))
        XCTAssertEqual(points.map(\.used), [12, 20])
        XCTAssertEqual(History.add(points, window: window(20), at: Date(timeIntervalSince1970: t + 3700)), points)
        XCTAssertEqual(History.add(points, window: window(1), at: Date(timeIntervalSince1970: t + 9 * 86400)).count, 1)
        XCTAssertEqual(LimitPoint(plist: points[0].plist), points[0])
    }
}
