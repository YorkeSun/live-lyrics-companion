import Foundation

final class LyricService {
    static let shared = LyricService()

    private let lock = NSLock()
    private(set) var nowPlaying: NowPlaying?
    private(set) var doc: LyricDoc?
    private(set) var status: String = "idle"     // idle / searching / ok / notfound
    private(set) var statusText: String = ""
    private var resolvedKey: String = ""
    private var resolving = false
    private var simActive = false
    var leadSec: Double
    private var platformLeadSec: [String: Double] = [:]
    /// v0.3.2：所有平台默认偏移一律为 0，由使用者按实际听感自行调节（不再内置 QQ 补偿值）。
    private static let defaultPlatformLead: [String: Double] = [:]

    private let workQueue = DispatchQueue(label: "lyricbridge.lyricservice", qos: .userInitiated)

    private let cacheDir: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = base.appendingPathComponent("LyricBridge/cache", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    private init() {
        leadSec = UserDefaults.standard.double(forKey: "leadSec")
        // v0.3.2 一次性迁移：清掉旧版保存的平台偏移，全部回到 0（之后用户手动调的值正常保存）
        if !UserDefaults.standard.bool(forKey: "v032LeadReset") {
            UserDefaults.standard.set(true, forKey: "v032LeadReset")
            UserDefaults.standard.removeObject(forKey: "platformLeadSec")
        }
        if let d = UserDefaults.standard.dictionary(forKey: "platformLeadSec") {
            for (k, v) in d {
                if let n = v as? NSNumber { platformLeadSec[k] = n.doubleValue }
            }
        }
    }

    // MARK: - Called from the polling timer (main thread)

    func update(_ np: NowPlaying?) {
        lock.lock()
        if simActive && (np == nil || np!.title.isEmpty) {
            // a simulated track is active; ignore real polling that reports nothing
            lock.unlock()
            return
        }
        var usable: NowPlaying? = nil
        if let n = np, !n.title.isEmpty {
            let p = n.platform
            let core = ["netease", "qq", "soda"].contains(p)
            if core {
                if Prefs.shared.enabledPlatforms.contains(p) { usable = n }
            } else if Prefs.shared.otherPlayers {
                usable = n
            }
        }
        nowPlaying = usable
        guard let np = usable else {
            // nothing playing, or the playing platform is disabled in the control panel
            if doc != nil { doc = nil }
            resolvedKey = ""
            status = "idle"
            statusText = ""
            lock.unlock()
            return
        }
        let key = np.trackKey
        if key != resolvedKey && !resolving {
            resolving = true
            status = "searching"
            statusText = "正在匹配歌词…"
            doc = nil
            lock.unlock()
            workQueue.async { [weak self] in
                self?.resolve(np: np, key: key)
            }
            return
        }
        lock.unlock()
    }

    /// Debug helper: pretend `np` is playing and resolve its lyric (used by /debug/sim).
    func simulate(_ np: NowPlaying) {
        lock.lock()
        if np.title.isEmpty {
            simActive = false
            lock.unlock()
            update(nil)
            return
        }
        simActive = true
        resolvedKey = ""
        resolving = false
        lock.unlock()
        update(np)
    }

    func reResolve() {
        lock.lock()
        resolvedKey = ""
        if resolving { lock.unlock(); return }
        if let np = nowPlaying, !np.title.isEmpty {
            resolving = true
            status = "searching"
            statusText = "正在匹配歌词…"
            lock.unlock()
            workQueue.async { [weak self] in self?.resolve(np: np, key: np.trackKey) }
        } else {
            lock.unlock()
        }
    }

    func adjustLead(by delta: Double) {
        lock.lock()
        leadSec = (leadSec + delta * 1000).rounded() / 1000
        if abs(leadSec) < 0.001 { leadSec = 0 }
        let v = leadSec
        lock.unlock()
        UserDefaults.standard.set(v, forKey: "leadSec")
    }

    func resetLead() {
        lock.lock(); leadSec = 0; lock.unlock()
        UserDefaults.standard.set(0.0, forKey: "leadSec")
    }

    func setGlobalLead(_ v: Double) {
        var x = (v * 100).rounded() / 100
        if abs(x) < 0.005 { x = 0 }
        lock.lock(); leadSec = x; lock.unlock()
        UserDefaults.standard.set(x, forKey: "leadSec")
    }

    /// Called when the platform checkboxes change: drop the cached resolution and re-evaluate.
    func platformsChanged() {
        lock.lock()
        let np = nowPlaying
        resolvedKey = ""
        lock.unlock()
        if let np = np { update(np) }
    }

    // MARK: - Per-platform lead (e.g. QQ is ~1s behind)

    func currentPlatform() -> String {
        lock.lock(); defer { lock.unlock() }
        return nowPlaying?.platform ?? ""
    }

    private func platformLeadLocked(_ platform: String) -> Double {
        if let v = platformLeadSec[platform] { return v }
        return Self.defaultPlatformLead[platform] ?? 0
    }

    func platformLead(for platform: String) -> Double {
        lock.lock(); defer { lock.unlock() }
        return platformLeadLocked(platform)
    }

    func adjustPlatformLead(by delta: Double, platform: String) {
        guard !platform.isEmpty else { return }
        lock.lock()
        var v = platformLeadLocked(platform) + delta
        v = (v * 1000).rounded() / 1000
        if abs(v) < 0.001 { v = 0 }
        platformLeadSec[platform] = v
        let dict = platformLeadSec
        lock.unlock()
        UserDefaults.standard.set(dict, forKey: "platformLeadSec")
    }

    func setPlatformLead(_ v: Double, platform: String) {
        guard !platform.isEmpty else { return }
        var x = (v * 100).rounded() / 100
        if abs(x) < 0.005 { x = 0 }
        lock.lock()
        platformLeadSec[platform] = x
        let dict = platformLeadSec
        lock.unlock()
        UserDefaults.standard.set(dict, forKey: "platformLeadSec")
    }

    func resetPlatformLead(platform: String) {
        guard !platform.isEmpty else { return }
        lock.lock()
        platformLeadSec.removeValue(forKey: platform)
        let dict = platformLeadSec
        lock.unlock()
        UserDefaults.standard.set(dict, forKey: "platformLeadSec")
    }

    // MARK: - Resolution (background queue)

    private func resolve(np: NowPlaying, key: String) {
        let platform = np.platform
        let enabledSet = Prefs.shared.enabledPlatforms
        let enabled = ["netease", "qq", "soda"].filter { enabledSet.contains($0) }
        let order: [String]
        if platform == "other" || !enabled.contains(platform) { order = enabled }
        else { order = ([platform] + enabled.filter { $0 != platform }) }

        var foundDoc: LyricDoc?
        var foundStatus = "notfound"
        var foundText = "未找到匹配歌词"

        let keyword = "\(np.title) \(np.artist)".trimmingCharacters(in: .whitespaces)
        for (idx, p) in order.enumerated() {
            // 其它播放器（other）以及当前平台失败时，按顺序回退到其余已启用的歌词源
            let candidates = Self.search(p, keyword: keyword)
            guard let best = Self.pickBest(candidates: candidates, np: np) else { continue }
            if let raw = Self.lyric(p, id: best.id) {
                let doc = LyricParser.buildDoc(platform: p, id: best.id, title: best.title, raw: raw)
                if !doc.lines.isEmpty {
                    foundDoc = doc
                    foundStatus = "ok"
                    foundText = "歌词：\(doc.title) · \(doc.platform)\(doc.verbatim ? " · 逐字" : "") · \(doc.lines.count) 行"
                    self.saveCache(doc)
                    break
                }
            }
        }

        lock.lock()
        if nowPlaying?.trackKey == key {
            doc = foundDoc
            status = foundStatus
            statusText = foundText
            resolvedKey = key
        }
        resolving = false
        lock.unlock()
    }

    private static func search(_ platform: String, keyword: String) -> [Candidate] {
        switch platform {
        case "netease": return NetEaseProvider.search(keyword: keyword)
        case "qq": return QQProvider.search(keyword: keyword)
        case "soda": return SodaProvider.search(keyword: keyword)
        default: return []
        }
    }

    private static func lyric(_ platform: String, id: String) -> RawLyric? {
        switch platform {
        case "netease": return NetEaseProvider.lyric(id: id)
        case "qq": return QQProvider.lyric(mid: id)
        case "soda":
            var result: RawLyric?
            let sem = DispatchSemaphore(value: 0)
            SodaProvider.lyric(trackId: id) { r in
                result = r
                sem.signal()
            }
            _ = sem.wait(timeout: .now() + 30)
            return result
        default: return nil
        }
    }

    // MARK: - Matching

    private static func stripBrackets(_ s: String) -> String {
        var out = ""
        var depth = 0
        for ch in s {
            if "([【《（".contains(ch) { depth += 1 }
            else if ")]】》）".contains(ch) { if depth > 0 { depth -= 1 } }
            else if depth == 0 { out.append(ch) }
        }
        return out
    }

    /// Traditional Chinese -> Simplified Chinese (so 傳統歌名 can match 简体搜索词)
    private static func toSimplified(_ s: String) -> String {
        return s.applyingTransform(StringTransform("Traditional-Simplified"), reverse: false) ?? s
    }

    private static func norm(_ s: String) -> String {
        let stripped = toSimplified(stripBrackets(s)).lowercased()
        let drop = CharacterSet.whitespacesAndNewlines.union(CharacterSet.punctuationCharacters).union(CharacterSet.symbols)
        return String(stripped.unicodeScalars.filter { !drop.contains($0) })
    }

    private static func normFull(_ s: String) -> String {
        let lower = toSimplified(s).lowercased()
        let drop = CharacterSet.whitespacesAndNewlines.union(CharacterSet.punctuationCharacters).union(CharacterSet.symbols)
        return String(lower.unicodeScalars.filter { !drop.contains($0) })
    }

    private static let noiseWords = ["cover", "翻唱", "伴奏", "instrumental", "remix", "dj版", "live", "现场", "纯音乐", "片段"]

    private static func hasNoise(_ s: String) -> Bool {
        let lower = toSimplified(s).lowercased()
        return noiseWords.contains { lower.contains($0) }
    }

    private static func pickBest(candidates: [Candidate], np: NowPlaying) -> Candidate? {
        guard !candidates.isEmpty else { return nil }
        let q1 = norm(np.title)
        let q2 = normFull(np.title)
        let qa = norm(np.artist)
        var best: (Candidate, Double)?
        for c in candidates {
            let ct1 = norm(c.title)
            let ct2 = normFull(c.title)
            var score = 0.0
            if ct1 == q1 || ct2 == q2 { score += 60 }
            else if !q1.isEmpty && (ct1.contains(q1) || q1.contains(ct1)) { score += 32 }
            else if !q2.isEmpty && (ct2.contains(q2) || q2.contains(ct2)) { score += 26 }
            else { score += 5 }

            if !np.artist.isEmpty && !c.artists.isEmpty {
                let cands = c.artists.map { norm($0) }
                if cands.contains(where: { !$0.isEmpty && $0 == qa }) { score += 38 }
                else if cands.contains(where: { !$0.isEmpty && ($0.contains(qa) || qa.contains($0)) }) { score += 22 }
                else { score -= 12 }
            }

            // demote covers / instrumentals / remixes unless the playing track itself is one
            if hasNoise(c.title) && !hasNoise(np.title) { score -= 30 }

            if c.durationMs > 0 && np.duration > 0 {
                let diff = abs(c.durationMs - np.duration * 1000.0)
                if diff <= 2000 { score += 25 }
                else if diff <= 6000 { score += 12 }
                else if diff > 20000 { score -= 25 }
            }
            if best == nil || score > best!.1 { best = (c, score) }
        }
        guard let b = best, b.1 >= 35 else { return nil }
        return b.0
    }

    // MARK: - Cache

    private func saveCache(_ doc: LyricDoc) {
        let name = "\(doc.platform)_\(doc.id).json"
        let url = cacheDir.appendingPathComponent(name)
        if let data = try? JSONEncoder().encode(doc) {
            try? data.write(to: url, options: .atomic)
        }
    }

    // MARK: - Snapshot for HTTP

    private static func convertScript(_ s: String, mode: String) -> String {
        switch mode {
        case "simplified":
            return s.applyingTransform(StringTransform("Traditional-Simplified"), reverse: false) ?? s
        case "traditional":
            return s.applyingTransform(StringTransform("Simplified-Traditional"), reverse: false) ?? s
        default:
            return s
        }
    }

    private func localizedDoc(_ doc: LyricDoc, mode: String) -> LyricDoc {
        guard mode == "simplified" || mode == "traditional" else { return doc }
        var out = doc
        out.lines = doc.lines.map { line in
            var l = line
            l.text = Self.convertScript(line.text, mode: mode)
            if let tr = line.tr { l.tr = Self.convertScript(tr, mode: mode) }
            if let words = line.words {
                l.words = words.map { w in
                    var x = w
                    x.w = Self.convertScript(w.w, mode: mode)
                    return x
                }
            }
            return l
        }
        return out
    }

    /// 当前正在唱的那一行（用于菜单栏显示；没有则返回 nil）
    func currentLineText() -> String? {
        lock.lock()
        defer { lock.unlock() }
        guard let np = nowPlaying, let doc = self.doc, !doc.lines.isEmpty else { return nil }
        let pos = np.position() + leadSec + platformLeadLocked(np.platform)
        var ans: String?
        for l in doc.lines {
            if l.t <= pos + 0.05 { ans = l.text } else { break }
        }
        let mode = Prefs.shared.style.convertScript
        if let a = ans, !a.isEmpty { return Self.convertScript(a, mode: mode) }
        return nil
    }

    func stateData() -> Data {
        lock.lock()
        let np = nowPlaying
        let rawDoc = self.doc
        let st = status
        let stText = statusText
        let lead = leadSec
        let pLead = platformLeadLocked(np?.platform ?? "")
        lock.unlock()
        let doc = rawDoc.map { localizedDoc($0, mode: Prefs.shared.style.convertScript) }

        var leads: [String: Double] = [:]
        for p in ["netease", "qq", "soda", "other"] { leads[p] = platformLeadLocked(p) }
        var dict: [String: Any] = [
            "status": st,
            "statusText": stText,
            "lead": lead + pLead,
            "leadGlobal": lead,
            "leadPlatform": pLead,
            "platformLeads": leads,
            "style": Prefs.shared.styleDict(),
            "enabledPlatforms": Array(Prefs.shared.enabledPlatforms).sorted(),
            "otherPlayers": Prefs.shared.otherPlayers,
            "serverTime": Date().timeIntervalSince1970
        ]
        if let np = np, !np.title.isEmpty {
            dict["track"] = [
                "title": np.title,
                "artist": np.artist,
                "album": np.album,
                "duration": np.duration,
                "elapsed": np.elapsed,
                "rate": np.rate,
                "timestamp": np.timestamp,
                "playing": np.playing,
                "platform": np.platform,
                "app": np.playerLabel,
                "bundleId": np.bundleId
            ]
        } else {
            dict["track"] = NSNull()
        }
        if let doc = doc, let d = try? JSONEncoder().encode(doc), let obj = try? JSONSerialization.jsonObject(with: d) {
            dict["lyric"] = obj
        } else {
            dict["lyric"] = NSNull()
        }
        return (try? JSONSerialization.data(withJSONObject: dict)) ?? Data("{}".utf8)
    }

    func menuSummary() -> (track: String, lyric: String, platform: String) {
        lock.lock()
        defer { lock.unlock() }
        if let np = nowPlaying, !np.title.isEmpty {
            let playing = np.playing ? "" : "（已暂停）"
            return ("\(np.title) — \(np.artist)\(playing)", statusText.isEmpty ? "歌词：—" : statusText, np.platform)
        }
        return ("当前无播放", "歌词：—", "")
    }
}