import Foundation

struct Word: Codable {
    var t: Double   // absolute start time in seconds (song position)
    var d: Double   // duration in seconds
    var w: String   // text
}

struct LyricLine: Codable {
    var t: Double           // start time (seconds)
    var e: Double           // end time (seconds)
    var text: String
    var tr: String?         // translation (optional)
    var ro: String?         // romanization (optional)
    var words: [Word]?      // word-level timing (optional)
}

struct LyricDoc: Codable {
    var platform: String    // netease / qq / soda
    var id: String
    var title: String
    var verbatim: Bool
    var lines: [LyricLine]
}

struct Candidate {
    var id: String
    var title: String
    var artists: [String]
    var durationMs: Double
}

struct RawLyric {
    var lrc: String?
    var trans: String?
    var roma: String?
    var verbatim: String?
    var verbatimKind: String?   // "yrc" (netease) / "krc" (soda) / "qrc" (qq)
}

struct NowPlaying {
    var title: String = ""
    var artist: String = ""
    var album: String = ""
    var duration: Double = 0
    var elapsed: Double = 0
    var rate: Double = 0
    var timestamp: Double = 0
    var playing: Bool = false
    var bundleId: String = ""
    var appName: String = ""

    var trackKey: String {
        "\(bundleId)|\(title)|\(artist)|\(Int(duration.rounded()))"
    }

    /// Song position in seconds, extrapolated from the MediaRemote anchor.
    func position(at now: Double = Date().timeIntervalSince1970) -> Double {
        let r = rate > 0.001 ? rate : (playing ? 1.0 : 0.0)
        if r <= 0 { return elapsed }
        let anchor = timestamp > 0 ? timestamp : now
        return elapsed + max(0, now - anchor) * r
    }

    /// 歌词平台：netease / qq / soda（三家原生接口），其余播放器统一 "other"（走系统 Now Playing + 已启用的三家歌词源）
    var platform: String {
        let b = bundleId.lowercased()
        if b.contains("netease") { return "netease" }
        if b.contains("qqmusic") { return "qq" }
        if b.contains("soda") || b.contains("qishui") { return "soda" }
        return "other"
    }

    /// 其它常见播放器的友好名称（仅用于界面显示）
    var playerLabel: String {
        let b = bundleId.lowercased()
        if platform != "other" { return appName }
        if b.contains("apple.music") { return "Apple Music" }
        if b.contains("spotify") { return "Spotify" }
        if b.contains("kuwo") { return "酷我音乐" }
        if b.contains("kugou") { return "酷狗音乐" }
        if b.contains("lx-music") || b.contains("lxmusic") { return "洛雪音乐" }
        if b.contains("bodian") { return "波点音乐" }
        if b.contains("migu") { return "咪咕音乐" }
        if b.contains("vox") { return "VOX" }
        if b.contains("kaset") || b.contains("youtubemusic") { return "YouTube Music" }
        if b.contains("foobar2000") { return "foobar2000" }
        if b.contains("iina") { return "IINA" }
        if b.contains("vlc") { return "VLC" }
        return appName.isEmpty ? "其他播放器" : appName
    }
}