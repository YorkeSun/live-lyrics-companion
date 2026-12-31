import Foundation

enum LyricParser {

    // MARK: - LRC

    /// Parse "[mm:ss.xx]text" lines. Returns sorted [(seconds, text)].
    static func parseLRC(_ text: String) -> [(t: Double, text: String)] {
        var out: [(Double, String)] = []
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        for raw in normalized.components(separatedBy: "\n") {
            var line = raw.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }
            var times: [Double] = []
            while line.hasPrefix("["), let close = line.firstIndex(of: "]") {
                let tag = String(line[line.index(after: line.startIndex)..<close])
                if let t = parseLrcTime(tag) {
                    times.append(t)
                    line = String(line[line.index(after: close)...]).trimmingCharacters(in: .whitespaces)
                } else {
                    break
                }
            }
            guard !times.isEmpty else { continue }
            let txt = line
            for t in times { out.append((t, txt)) }
        }
        return out.sorted { $0.0 < $1.0 }
    }

    private static func parseLrcTime(_ tag: String) -> Double? {
        let comps = tag.split(separator: ":")
        guard comps.count == 2, let m = Double(comps[0]) else { return nil }
        let secStr = comps[1].replacingOccurrences(of: ",", with: ".")
        guard let s = Double(secStr) else { return nil }
        return m * 60.0 + s
    }

    // MARK: - Verbatim formats

    /// NetEase YRC:  [lineStartMs,lineDurMs](wordStartMs,wordDurMs,0)字...
    /// Soda  KRC:   [lineStartMs,lineDurMs]<wordOffsetMs,wordDurMs,0>字...
    /// QQ    QRC:   [lineStartMs,lineDurMs]字(wordStartMs,wordDurMs)字...
    static func parseVerbatim(_ body: String, kind: String) -> [LyricLine] {
        var result: [LyricLine] = []
        let open: Character = (kind == "krc") ? "<" : "("
        let close: Character = (kind == "krc") ? ">" : ")"
        let normalized = body.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")

        for raw in normalized.components(separatedBy: "\n") {
            let s = raw.trimmingCharacters(in: .whitespaces)
            guard s.hasPrefix("["), let rb = s.firstIndex(of: "]") else { continue }
            let head = s[s.index(after: s.startIndex)..<rb]
            let hp = head.split(separator: ",")
            guard hp.count >= 2, let startMs = Int(hp[0]), let durMs = Int(hp[1]) else { continue }
            if startMs == 0 && durMs == 0 { continue }  // credits lines

            let rest = s[s.index(after: rb)...]
            var words: [Word] = []
            var leading = ""
            var cursor = rest.startIndex
            var idx = rest.startIndex

            while idx < rest.endIndex {
                if rest[idx] == open, let closeIdx = rest[idx...].firstIndex(of: close) {
                    let between = String(rest[cursor..<idx])
                    if !between.isEmpty {
                        if words.isEmpty { leading += between } else { words[words.count - 1].w += between }
                    }
                    let inner = rest[rest.index(after: idx)..<closeIdx]
                    let parts = inner.split(separator: ",")
                    if parts.count >= 2, let a = Int(parts[0]), let b = Int(parts[1]) {
                        let wt: Double, wd: Double
                        if kind == "krc" {
                            wt = Double(startMs + a) / 1000.0
                            wd = Double(b) / 1000.0
                        } else {
                            wt = Double(a) / 1000.0
                            wd = Double(b) / 1000.0
                        }
                        words.append(Word(t: wt, d: wd, w: ""))
                    }
                    cursor = rest.index(after: closeIdx)
                    idx = cursor
                } else {
                    idx = rest.index(after: idx)
                }
            }
            let tail = String(rest[cursor...])
            if !tail.isEmpty {
                if words.isEmpty { leading += tail } else { words[words.count - 1].w += tail }
            }
            if words.isEmpty && leading.isEmpty { continue }
            if !leading.isEmpty {
                words.insert(Word(t: Double(startMs) / 1000.0, d: 0, w: leading), at: 0)
            }
            let lineStart = Double(startMs) / 1000.0
            let lineEnd: Double
            if durMs > 0 { lineEnd = Double(startMs + durMs) / 1000.0 }
            else { lineEnd = words.last.map { $0.t + $0.d } ?? (lineStart + 5.0) }
            let text = words.map { $0.w }.joined()
            if text.trimmingCharacters(in: .whitespaces).isEmpty { continue }
            result.append(LyricLine(t: lineStart, e: max(lineEnd, lineStart + 0.1), text: text, tr: nil, ro: nil, words: words))
        }
        return result.sorted { $0.t < $1.t }
    }

    // MARK: - Assemble

    static func buildDoc(platform: String, id: String, title: String, raw: RawLyric) -> LyricDoc {
        var lines: [LyricLine] = []
        var verbatim = false

        if let v = raw.verbatim, !v.isEmpty, let kind = raw.verbatimKind {
            let vl = parseVerbatim(v, kind: kind)
            if !vl.isEmpty {
                lines = vl
                verbatim = true
            }
        }
        if !verbatim, let l = raw.lrc, !l.isEmpty {
            lines = parseLRC(l).map { LyricLine(t: $0.t, e: 0, text: $0.text, tr: nil, ro: nil, words: nil) }
        }
        // drop empty text lines
        lines = lines.filter { !$0.text.trimmingCharacters(in: .whitespaces).isEmpty }

        // fill line end times for plain LRC
        for i in lines.indices {
            if lines[i].e <= lines[i].t {
                if i + 1 < lines.count && lines[i + 1].t > lines[i].t {
                    lines[i].e = lines[i + 1].t
                } else {
                    lines[i].e = lines[i].t + 6.0
                }
            }
        }
        attach(&lines, text: raw.trans, translate: true)
        attach(&lines, text: raw.roma, translate: false)

        return LyricDoc(platform: platform, id: id, title: title, verbatim: verbatim, lines: lines)
    }

    /// Attach translation / romanization lines by nearest timestamp.
    private static func attach(_ lines: inout [LyricLine], text: String?, translate: Bool) {
        guard let text = text, !text.isEmpty else { return }
        // 过滤 "//"、"/"、纯标点等占位译文行（QQ 译文接口对无译文行返回 //）
        let entries = parseLRC(text).filter { e in
            let t = e.text.trimmingCharacters(in: .whitespaces)
            if t.isEmpty { return false }
            return t.contains(where: { $0.isLetter || $0.isNumber })
        }
        guard !entries.isEmpty else { return }
        var cursor = 0
        for i in lines.indices {
            let t = lines[i].t
            while cursor + 1 < entries.count && entries[cursor + 1].t <= t { cursor += 1 }
            var bestIdx = cursor
            if cursor + 1 < entries.count {
                let d0 = abs(entries[cursor].t - t)
                let d1 = abs(entries[cursor + 1].t - t)
                if d1 < d0 { bestIdx = cursor + 1 }
            }
            if abs(entries[bestIdx].t - t) <= 1.0 {
                let value = entries[bestIdx].text
                if translate { lines[i].tr = value } else { lines[i].ro = value }
            }
        }
    }
}