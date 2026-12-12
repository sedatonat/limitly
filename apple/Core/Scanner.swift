import Foundation

// Claude Code ve Codex'in JSONL kayıtlarından token sayımı.
// Claude dosyaları bir kez okunur; sonraki taramalar yalnız eklenen satırları okur.
// Codex dosyaları zstd ile sıkıştırılmış: değişen dosya baştan açılır.
// Aynı yanıt birkaç satırda ve devam ettirilen oturumlarda tekrar eder: bir kez sayılır.

enum LogFormat { case claude, codex }

/// Codex'in her yanıtla bildirdiği limit doluluğu.
struct RateSnapshot: Codable, Equatable {
    struct Window: Codable, Equatable {
        var minutes: Int
        var used: Double
        var resetsAt: Double?
    }
    var time: Double
    var windows: [Window]
}

let hourSeconds = 3600.0
let daySeconds = 86400.0

struct Usage: Equatable {
    var input = 0, output = 0, write = 0, read = 0, requests = 0
    var total: Int { input + output + write + read }

    mutating func add(_ b: [Int]) {
        input += b[0]; output += b[1]; write += b[2]; read += b[3]; requests += b[4]
    }
}

struct ModelUsage: Identifiable, Equatable {
    let model: String
    var usage: Usage
    var id: String { model }
}

struct Period: Equatable {
    var usage = Usage()
    var models: [ModelUsage] = []
}

struct Day: Equatable {
    let start: Date
    var total: Int
}

struct Summary: Equatable {
    var periods: [String: Period]   // today, last5h, week, month
    var days: [Day]                 // son 7 gün, eskiden yeniye
    var fableChats = 0              // şu an Fable ile çalışan sohbet sayısı
}

/// Diske yazılan durum. Sözlük anahtarları metin: JSON'da okunaklı kalsın.
struct ScanState: Codable {
    static let currentVersion = 1
    var version = ScanState.currentVersion
    var files: [String: Int64] = [:]            // dosya → okunan son tam satırın sonu
    var buckets: [String: [String: [Int]]] = [:] // saat → model → [girdi, çıktı, önb. yazma, önb. okuma, istek]
    var seen: [String: [Int64]] = [:]           // gün → yanıt kimliklerinin özeti
    var rate: RateSnapshot?                     // Codex: en son bildirilen limitler
}

private struct Record {
    let hour: Int
    let day: Int
    let model: String
    let hash: Int64?
    let tokens: [Int]
    let time: Double
}

final class Scanner {
    static let keepDays = 31.0

    let roots: [URL]
    let format: LogFormat
    let cacheFile: URL?
    let now: () -> Date
    private(set) var state: ScanState
    private var seen = Set<Int64>()
    private var dirty = false
    /// Her sohbet dosyasında en son yanıt veren model ve zamanı (yalnız bellekte).
    private(set) var latest: [String: (model: String, time: Double)] = [:]

    /// Bu kadar süre içinde Fable yanıt verdiyse sohbet "Fable ile çalışıyor" sayılır.
    static let activeWindow = 10 * 60.0

    static func isFable(_ model: String) -> Bool { model.contains("fable") }

    init(roots: [URL], format: LogFormat = .claude, cacheFile: URL? = nil, now: @escaping () -> Date = Date.init) {
        self.roots = roots
        self.format = format
        self.cacheFile = cacheFile
        self.now = now
        state = ScanState()
        if let cacheFile, let data = try? Data(contentsOf: cacheFile),
           let saved = try? JSONDecoder().decode(ScanState.self, from: data),
           saved.version == ScanState.currentVersion {
            state = saved
        }
        for list in state.seen.values { seen.formUnion(list) }
    }

    // MARK: Tarama

    func scan(progress: ((Double) -> Void)? = nil) {
        let cutoff = now().addingTimeInterval(-Scanner.keepDays * daySeconds)
        prune(before: cutoff)

        var todo: [(path: String, offset: Int64, size: Int64)] = []
        var alive = Set<String>()
        for root in roots {
            for (path, size, modified) in Scanner.listLogs(root, format) where modified >= cutoff {
                alive.insert(path)
                let known = state.files[path] ?? 0
                if format == .codex {
                    // Sıkıştırılmış dosyada kaldığı yerden okunamaz: değiştiyse baştan.
                    // Daha önce sayılan yanıtlar kimlikleriyle elenir.
                    if size != known { todo.append((path, 0, size)) }
                } else {
                    let offset = size < known ? 0 : known // küçüldüyse yeniden yazılmış
                    if size > offset { todo.append((path, offset, size)) }
                }
            }
        }
        for path in state.files.keys where !alive.contains(path) { state.files[path] = nil }
        guard !todo.isEmpty else { progress?(1); return }

        // Dosyalar aynı anda okunur; sonuçlar dosya sırasıyla birleştirilir.
        let total = todo.reduce(0) { $0 + $1.size - $1.offset }
        var results = [(Int64, [Record], RateSnapshot?)?](repeating: nil, count: todo.count)
        let lock = NSLock()
        var done: Int64 = 0
        DispatchQueue.concurrentPerform(iterations: todo.count) { i in
            let t = todo[i]
            let result = try? Scanner.read(path: t.path, from: t.offset, to: t.size, cutoff: cutoff, format: format)
            lock.lock()
            results[i] = result
            done += t.size - t.offset
            let ratio = total > 0 ? Double(done) / Double(total) : 1
            lock.unlock()
            progress?(ratio)
        }
        for (i, t) in todo.enumerated() {
            // Silinmiş ya da okunamayan dosya: sonraki taramada yeniden denenir.
            guard let (consumed, records, rate) = results[i] else { continue }
            state.files[t.path] = consumed
            if let rate, rate.time >= (state.rate?.time ?? 0) { state.rate = rate }
            for r in records { add(r) }
            if let last = records.max(by: { $0.time < $1.time }), last.time >= (latest[t.path]?.time ?? 0) {
                latest[t.path] = (last.model, last.time)
            }
            dirty = true
        }
    }

    private func add(_ r: Record) {
        if let hash = r.hash {
            guard seen.insert(hash).inserted else { return }
            state.seen[String(r.day), default: []].append(hash)
        }
        var models = state.buckets[String(r.hour), default: [:]]
        var b = models[r.model, default: [0, 0, 0, 0, 0]]
        for k in 0..<5 { b[k] += r.tokens[k] }
        models[r.model] = b
        state.buckets[String(r.hour)] = models
    }

    private func prune(before cutoff: Date) {
        let limit = cutoff.timeIntervalSince1970
        for key in state.buckets.keys where (Double(key)! + 1) * hourSeconds < limit { state.buckets[key] = nil }
        for (key, list) in state.seen where (Double(key)! + 1) * daySeconds < limit {
            seen.subtract(list)
            state.seen[key] = nil
        }
    }

    func save() throws {
        guard let cacheFile, dirty else { return }
        try FileManager.default.createDirectory(at: cacheFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        // .atomic: geçici dosyaya yazıp yer değiştirir; yarım dosya kalmaz.
        try JSONEncoder().encode(state).write(to: cacheFile, options: .atomic)
        dirty = false
    }

    // MARK: Dosyalar

    static func listLogs(_ root: URL, _ format: LogFormat = .claude) -> [(String, Int64, Date)] {
        let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey]
        guard let walker = FileManager.default.enumerator(at: root, includingPropertiesForKeys: keys) else { return [] }
        var out: [(String, Int64, Date)] = []
        let wanted = { (url: URL) in
            format == .claude ? url.pathExtension == "jsonl"
                              : url.lastPathComponent.hasSuffix(".jsonl") || url.lastPathComponent.hasSuffix(".jsonl.zst")
        }
        for case let url as URL in walker where wanted(url) {
            guard let v = try? url.resourceValues(forKeys: Set(keys)), v.isRegularFile == true else { continue }
            out.append((url.path, Int64(v.fileSize ?? 0), v.contentModificationDate ?? .distantPast))
        }
        return out
    }

    /// Tamamlanmış satırları işler; son tam satırın bittiği konumu döndürür.
    private static func read(path: String, from offset: Int64, to size: Int64, cutoff: Date,
                             format: LogFormat) throws -> (Int64, [Record], RateSnapshot?) {
        var records: [Record] = []
        var context = CodexContext(session: path)
        let limit = cutoff.timeIntervalSince1970
        var lines = LineSplitter(start: offset)
        let handle = { (line: UnsafeRawBufferPointer) in
            switch format {
            case .claude: parseClaude(line, limit, &records)
            case .codex: parseCodex(line, limit, &records, &context)
            }
        }

        if path.hasSuffix(".zst") {
            guard try Zstd.stream(URL(fileURLWithPath: path), { lines.feed($0, handle) }) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            return (size, records, context.rate) // sıkıştırılmış dosyada konum: dosya boyu
        }

        let file = try FileHandle(forReadingFrom: URL(fileURLWithPath: path))
        defer { try? file.close() }
        try file.seek(toOffset: UInt64(offset))
        var pos = offset
        while pos < size {
            let want = Int(min(1 << 20, size - pos))
            guard let chunk = try file.read(upToCount: want), !chunk.isEmpty else { break }
            chunk.withUnsafeBytes { lines.feed($0, handle) }
            pos += Int64(chunk.count)
        }
        return (lines.consumed, records, context.rate)
    }

    /// Parçaları satırlara böler; yarım kalan son satırı bir sonraki parçaya saklar.
    private struct LineSplitter {
        var consumed: Int64
        private var pos: Int64
        private var rest = Data()

        init(start: Int64) { consumed = start; pos = start }

        mutating func feed(_ raw: UnsafeRawBufferPointer, _ handle: (UnsafeRawBufferPointer) -> Void) {
            guard let base = raw.baseAddress else { return }
            let n = raw.count
            var start = 0
            while start < n, let p = memchr(base + start, 10, n - start) {
                let nl = base.distance(to: UnsafeRawPointer(p))
                if rest.isEmpty {
                    handle(UnsafeRawBufferPointer(start: base + start, count: nl - start))
                } else {
                    rest.append(base.assumingMemoryBound(to: UInt8.self) + start, count: nl - start)
                    rest.withUnsafeBytes { handle($0) }
                    rest.removeAll(keepingCapacity: true)
                }
                start = nl + 1
                consumed = pos + Int64(start)
            }
            if start < n { rest.append(base.assumingMemoryBound(to: UInt8.self) + start, count: n - start) }
            pos += Int64(n)
        }
    }

    private static let needle = Array("\"usage\"".utf8)

    private static func parseClaude(_ line: UnsafeRawBufferPointer, _ limit: Double, _ out: inout [Record]) {
        guard line.count > needle.count,
              memmem(line.baseAddress, line.count, needle, needle.count) != nil,
              let o = try? JSONSerialization.jsonObject(with: Data(line), options: []) as? [String: Any],
              let m = o["message"] as? [String: Any],
              let u = m["usage"] as? [String: Any],
              let model = m["model"] as? String, model != "<synthetic>",
              let stamp = o["timestamp"] as? String,
              let ts = parseTime(stamp), ts >= limit
        else { return }

        let int = { (key: String) in (u[key] as? NSNumber)?.intValue ?? 0 }
        var hash: Int64?
        if let id = m["id"] as? String {
            hash = fnv("\(id):\(o["requestId"] as? String ?? "")")
        }
        out.append(Record(
            hour: Int(floor(ts / hourSeconds)),
            day: Int(floor(ts / daySeconds)),
            model: model,
            hash: hash,
            tokens: [int("input_tokens"), int("output_tokens"), int("cache_creation_input_tokens"), int("cache_read_input_tokens"), 1],
            time: ts))
    }

    // MARK: Codex

    /// Bir Codex dosyası okunurken taşınan bilgi: oturum, o anki model, son limitler.
    private struct CodexContext {
        var session: String
        var model = "gpt"
        var rate: RateSnapshot?
    }

    private static let codexMarks = ["\"token_count\"", "\"turn_context\"", "\"thread_settings_applied\"", "\"session_meta\""].map { Array($0.utf8) }

    /// Codex satırları: session_meta (oturum), turn_context / thread_settings_applied (model),
    /// token_count (yanıt başına token ve o anki limitler).
    private static func parseCodex(_ line: UnsafeRawBufferPointer, _ limit: Double, _ out: inout [Record], _ ctx: inout CodexContext) {
        guard codexMarks.contains(where: { memmem(line.baseAddress, line.count, $0, $0.count) != nil }),
              let o = try? JSONSerialization.jsonObject(with: Data(line), options: []) as? [String: Any],
              let p = o["payload"] as? [String: Any]
        else { return }
        let kind = o["type"] as? String

        if kind == "session_meta" {
            if let id = p["id"] as? String { ctx.session = id }
            return
        }
        if kind == "turn_context" {
            if let model = p["model"] as? String { ctx.model = model }
            return
        }
        guard kind == "event_msg", let event = p["type"] as? String else { return }
        if event == "thread_settings_applied" {
            if let model = (p["thread_settings"] as? [String: Any])?["model"] as? String { ctx.model = model }
            return
        }
        guard event == "token_count", let stamp = o["timestamp"] as? String, let ts = parseTime(stamp) else { return }

        if let r = p["rate_limits"] as? [String: Any], (r["limit_id"] as? String ?? "codex") == "codex" {
            let windows = ["primary", "secondary"].compactMap { key -> RateSnapshot.Window? in
                guard let w = r[key] as? [String: Any], let used = w["used_percent"] as? NSNumber,
                      let minutes = w["window_minutes"] as? NSNumber else { return nil }
                return .init(minutes: minutes.intValue, used: used.doubleValue, resetsAt: (w["resets_at"] as? NSNumber)?.doubleValue)
            }
            if !windows.isEmpty, ts >= (ctx.rate?.time ?? 0) { ctx.rate = RateSnapshot(time: ts, windows: windows) }
        }

        guard ts >= limit, let info = p["info"] as? [String: Any],
              let last = info["last_token_usage"] as? [String: Any],
              let total = (info["total_token_usage"] as? [String: Any])?["total_tokens"] as? NSNumber
        else { return }
        let int = { (key: String) in (last[key] as? NSNumber)?.intValue ?? 0 }
        let cached = int("cached_input_tokens")
        out.append(Record(
            hour: Int(floor(ts / hourSeconds)),
            day: Int(floor(ts / daySeconds)),
            model: ctx.model,
            // Oturumdaki birikmiş toplam her yanıtta artar: yanıtı tek başına tanımlar.
            hash: fnv("codex:\(ctx.session):\(total.int64Value)"),
            tokens: [max(0, int("input_tokens") - cached), int("output_tokens"), int("cache_write_input_tokens"), cached, 1],
            time: ts))
    }

    /// 53 bit FNV-1a: her açılışta aynı sonucu verir ve JSON'da tam sayı olarak kalır.
    static func fnv(_ text: String) -> Int64 {
        var h: UInt64 = 0xcbf29ce484222325
        for byte in text.utf8 { h = (h ^ UInt64(byte)) &* 0x100000001b3 }
        return Int64(h & ((1 << 53) - 1))
    }

    /// "2026-12-08T03:31:16.577Z" → saniye. Biçim farklıysa yavaş yola düşer.
    static func parseTime(_ s: String) -> Double? {
        let b = Array(s.utf8)
        func num(_ from: Int, _ len: Int) -> Int? {
            var v = 0
            for i in from..<from + len {
                let c = Int(b[i]) - 48
                guard (0...9).contains(c) else { return nil }
                v = v * 10 + c
            }
            return v
        }
        if b.count >= 20, b[4] == 45, b[10] == 84, b.last == 90,
           let y = num(0, 4), let mo = num(5, 2), let d = num(8, 2),
           let h = num(11, 2), let mi = num(14, 2), let se = num(17, 2) {
            var t = tm()
            t.tm_year = Int32(y - 1900); t.tm_mon = Int32(mo - 1); t.tm_mday = Int32(d)
            t.tm_hour = Int32(h); t.tm_min = Int32(mi); t.tm_sec = Int32(se)
            var frac = 0.0
            if b.count > 21, b[19] == 46, let f = num(20, b.count - 21) { frac = Double(f) / pow(10, Double(b.count - 21)) }
            return Double(timegm(&t)) + frac
        }
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = f.date(from: s) { return date.timeIntervalSince1970 }
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: s)?.timeIntervalSince1970
    }

    // MARK: Özet

    /// Bugün, son 5 saat, son 7 ve 30 gün (yerel saat, saatlik hassasiyet) ve son 7 günün grafiği.
    func summary(calendar: Calendar = .current, weekStart: Date? = nil) -> Summary {
        let now = self.now()
        let midnight = calendar.startOfDay(for: now)
        let daysAgo = { (n: Int) in calendar.date(byAdding: .day, value: -n, to: midnight)! }
        var since: [String: Date] = [
            "today": midnight, "last5h": now.addingTimeInterval(-5 * hourSeconds),
            "week": daysAgo(6), "month": daysAgo(29),
        ]
        if let weekStart { since["reset"] = weekStart } // son limit sıfırlanmasından beri
        var periods: [String: Period] = [:]
        for (name, start) in since {
            var sum = Usage()
            var models: [String: Usage] = [:]
            for (hour, byModel) in state.buckets where (Double(hour)! + 1) * hourSeconds > start.timeIntervalSince1970 {
                for (model, b) in byModel {
                    sum.add(b)
                    models[model, default: Usage()].add(b)
                }
            }
            periods[name] = Period(
                usage: sum,
                models: models.map { ModelUsage(model: $0.key, usage: $0.value) }
                    .sorted { $0.usage.total != $1.usage.total ? $0.usage.total > $1.usage.total : $0.model < $1.model })
        }
        var days = (0...6).reversed().map { Day(start: daysAgo($0), total: 0) }
        for (hour, byModel) in state.buckets {
            let time = Double(hour)! * hourSeconds
            guard let i = days.lastIndex(where: { time + hourSeconds > $0.start.timeIntervalSince1970 }) else { continue }
            for b in byModel.values { days[i].total += b[0] + b[1] + b[2] + b[3] }
        }
        let recent = now.timeIntervalSince1970 - Scanner.activeWindow
        let fable = latest.values.filter { $0.time >= recent && Scanner.isFable($0.model) }.count
        return Summary(periods: periods, days: days, fableChats: fable)
    }
}
