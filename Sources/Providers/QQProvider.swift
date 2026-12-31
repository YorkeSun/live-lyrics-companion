import Foundation

enum QQProvider {
    private static let referer = "https://y.qq.com/"

    // MARK: Search (smartbox, works without login)

    static func search(keyword: String) -> [Candidate] {
        var comps = URLComponents(string: "https://c.y.qq.com/splcloud/fcgi-bin/smartbox_new.fcg")!
        comps.queryItems = [
            .init(name: "key", value: keyword),
            .init(name: "format", value: "json"),
            .init(name: "inCharset", value: "utf-8"),
            .init(name: "outCharset", value: "utf-8"),
            .init(name: "utf8", value: "1")
        ]
        guard let url = comps.url, let j = HTTP.json(url, headers: ["Referer": referer]) else { return [] }
        guard let data = j["data"] as? [String: Any],
              let song = data["song"] as? [String: Any],
              let list = song["itemlist"] as? [[String: Any]] else { return [] }
        return list.compactMap { s in
            guard let mid = s["mid"] as? String, !mid.isEmpty else { return nil }
            let name = s["name"] as? String ?? ""
            let singer = s["singer"] as? String ?? ""
            let artists = singer.split(separator: "/").map { String($0).trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            return Candidate(id: mid, title: name, artists: artists, durationMs: 0)
        }
    }

    // MARK: Lyric

    static func lyric(mid: String) -> RawLyric? {
        var lrc: String?
        var trans: String?
        var roma: String?
        var qrcText: String?

        let body: [String: Any] = [
            "comm": ["ct": 24, "cv": 0, "uin": "0", "format": "json"],
            "req": [
                "module": "music.musichallSong.PlayLyricInfo",
                "method": "GetPlayLyricInfo",
                "param": ["songMID": mid, "lyricType": 1, "trans": 1, "roma": 1]
            ]
        ]
        if let j = HTTP.json(URL(string: "https://u.y.qq.com/cgi-bin/musicu.fcg")!, method: "POST",
                             headers: ["Referer": referer], jsonBody: body),
           let req = j["req"] as? [String: Any],
           let data = req["data"] as? [String: Any] {
            lrc = HTTP.b64decode(data["lyric"] as? String)
            trans = HTTP.b64decode(data["trans"] as? String)
            roma = HTTP.b64decode(data["roma"] as? String)

            if let q = data["qrc"] as? String, !q.isEmpty {
                if let text = decodeQrcPayload(q) {
                    qrcText = text
                }
            }
        }

        // Optional: QQ cookie enables the classic lyric_download endpoint (verbatim QRC).
        if qrcText == nil, let cookie = UserDefaults.standard.string(forKey: "qqCookie"), !cookie.isEmpty {
            if let dl = lyricDownload(mid: mid, cookie: cookie) {
                qrcText = dl.qrc
                if trans == nil || trans?.isEmpty == true { trans = dl.trans }
                if roma == nil || roma?.isEmpty == true { roma = dl.roma }
            }
        }

        if lrc == nil && qrcText == nil { return nil }
        return RawLyric(lrc: lrc, trans: trans, roma: roma, verbatim: qrcText, verbatimKind: "qrc")
    }

    /// Accepts hex, base64(hex) or base64(plain qrc text).
    static func decodeQrcPayload(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let t = attemptDecryptHex(trimmed) { return t }
        if let d = Data(base64Encoded: trimmed) {
            if let s = String(data: d, encoding: .utf8) {
                if let t = attemptDecryptHex(s) { return t }
                if s.contains("[") { return QRC.extractQrcText(from: s) ?? s }
            }
        }
        return nil
    }

    private static func attemptDecryptHex(_ s: String) -> String? {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard t.count >= 16, t.count % 2 == 0 else { return nil }
        guard t.allSatisfy({ $0.isHexDigit }) else { return nil }
        guard let dec = QRC.decryptHex(t) else { return nil }
        return QRC.extractQrcText(from: dec)
    }

    private static func lyricDownload(mid: String, cookie: String) -> (qrc: String?, trans: String?, roma: String?)? {
        let url = URL(string: "https://c.y.qq.com/qqmusic/fcgi-bin/lyric_download.fcg")!
        let body = HTTP.formBody([
            ("version", "15"), ("miniversion", "100"), ("lrctype", "4"), ("musicid", mid)
        ])
        let headers = ["Referer": "https://c.y.qq.com/", "Cookie": cookie, "Content-Type": "application/x-www-form-urlencoded"]
        guard let r = HTTP.request(url, method: "POST", headers: headers, body: body).data,
              var text = String(data: r, encoding: .utf8) else { return nil }
        text = text.replacingOccurrences(of: "<!--", with: "").replacingOccurrences(of: "-->", with: "")

        func cdata(_ tag: String) -> String? {
            guard let start = text.range(of: "<\(tag)"), let cStart = text.range(of: "<![CDATA[", range: start.upperBound..<text.endIndex),
                  let cEnd = text.range(of: "]]>", range: cStart.upperBound..<text.endIndex) else { return nil }
            return String(text[cStart.upperBound..<cEnd.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        func plain(_ hex: String) -> String? {
            guard !hex.isEmpty else { return nil }
            guard let dec = QRC.decryptHex(hex) else { return nil }
            return QRC.extractQrcText(from: dec) ?? dec
        }
        let qrc = cdata("content").flatMap(plain)
        let trans = cdata("contentts").flatMap(plain)
        let roma = cdata("contentroma").flatMap(plain)
        if qrc == nil && trans == nil && roma == nil { return nil }
        return (qrc, trans, roma)
    }
}