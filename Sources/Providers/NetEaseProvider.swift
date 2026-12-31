import Foundation

enum NetEaseProvider {
    private static let headers = ["Referer": "https://music.163.com/", "Cookie": "os=pc"]

    static func search(keyword: String) -> [Candidate] {
        var comps = URLComponents(string: "https://music.163.com/api/search/get/web")!
        comps.queryItems = [
            .init(name: "s", value: keyword),
            .init(name: "type", value: "1"),
            .init(name: "limit", value: "10"),
            .init(name: "offset", value: "0")
        ]
        guard let url = comps.url, let j = HTTP.json(url, headers: headers) else { return [] }
        let result = j["result"] as? [String: Any]
        let songs = result?["songs"] as? [[String: Any]] ?? []
        return songs.compactMap { s in
            guard let rawId = s["id"] else { return nil }
            let id: String
            if let i = rawId as? Int { id = String(i) } else { id = String(describing: rawId) }
            let name = s["name"] as? String ?? ""
            let artists = (s["artists"] as? [[String: Any]] ?? []).compactMap { $0["name"] as? String }
            var dur: Double = 0
            if let d = s["duration"] as? Double { dur = d }
            else if let d = s["dt"] as? Double { dur = d }
            else if let d = s["duration"] as? Int { dur = Double(d) }
            return Candidate(id: id, title: name, artists: artists, durationMs: dur)
        }
    }

    static func lyric(id: String) -> RawLyric? {
        var comps = URLComponents(string: "https://music.163.com/api/song/lyric")!
        comps.queryItems = [
            .init(name: "id", value: id),
            .init(name: "lv", value: "-1"),
            .init(name: "kv", value: "-1"),
            .init(name: "tv", value: "-1"),
            .init(name: "rv", value: "-1"),
            .init(name: "yv", value: "-1"),
            .init(name: "ytv", value: "-1"),
            .init(name: "yrv", value: "-1")
        ]
        guard let url = comps.url, let j = HTTP.json(url, headers: headers) else { return nil }
        func field(_ key: String) -> String? {
            guard let d = j[key] as? [String: Any], let s = d["lyric"] as? String, !s.isEmpty else { return nil }
            return s
        }
        let lrc = field("lrc")
        let trans = field("tlyric")
        let roma = field("romalrc")
        let yrc = field("yrc")
        if lrc == nil && yrc == nil { return nil }
        return RawLyric(lrc: lrc, trans: trans, roma: roma, verbatim: yrc, verbatimKind: "yrc")
    }
}