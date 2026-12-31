import Foundation

enum SodaProvider {
    static let sdkUA = "LunaOpenSDK/1.0.10"
    static let webUA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120 Safari/537.36"

    private static let lock = NSLock()
    private static var cachedToken: String?

    static var deviceId: String {
        if let s = UserDefaults.standard.string(forKey: "sodaDeviceId"), !s.isEmpty { return s }
        var s = "7"
        for _ in 0..<18 { s.append(String(Int.random(in: 0...9))) }
        UserDefaults.standard.set(s, forKey: "sodaDeviceId")
        return s
    }

    private static func platformParams() -> String {
        let dev = deviceId
        let ts = String(Int(Date().timeIntervalSince1970))
        let nonce = String(Int.random(in: 100_000_000...999_999_999))
        let p: [(String, String)] = [
            ("aid", "765213"), ("app_id", "765213"), ("app_name", "byte_autoservice_lite"),
            ("version_code", "100010"), ("version_name", "1.0.10"), ("channel", "bydSong"),
            ("sdk_aid", "753999"), ("caller_name", "luna_open_sdk"), ("sdk_version_code", "100000100"),
            ("sdk_version_name", "0.0.1"), ("sdk_channel", "Test"), ("vehicle_type", "BYD"),
            ("device_brand", "BYD"), ("device_type", "BYD"), ("device_platform", "android"),
            ("resolution", "1920x1080"), ("os_version", "13"), ("ac", "wifi"),
            ("device_id", dev), ("did", dev), ("iid", dev), ("vehicle_id", "qishui-" + dev),
            ("_timestamp", ts), ("_nonce", nonce)
        ]
        return p.map { "\($0.0)=\(HTTP.percentEncode($0.1))" }.joined(separator: "&")
    }

    private static func clientToken() -> String? {
        lock.lock()
        if let t = cachedToken { lock.unlock(); return t }
        lock.unlock()

        let urlStr = "https://open.qishui.com/api/luna/v1/platform/client/token/get/?" + platformParams() + "&trigger_type=cold_start"
        guard let url = URL(string: urlStr) else { return nil }
        guard let j = HTTP.json(url, headers: ["User-Agent": sdkUA], timeout: 20),
              let errNo = j["err_no"] as? Int, errNo == 0,
              let tok = j["client_token"] as? String, !tok.isEmpty else { return nil }
        lock.lock()
        cachedToken = tok
        lock.unlock()
        return tok
    }

    static func search(keyword: String) -> [Candidate] {
        let sid = UUID().uuidString.lowercased()
        let body: [String: Any] = [
            "q": keyword, "cursor": "0", "search_id": sid, "from_search_id": sid,
            "search_method": "input", "search_type": "track", "search_scene": "normal",
            "scene_name": "search", "ab_param": "", "last_viewed_media": [String: Any](),
            "common_params": [String: Any]()
        ]
        for attempt in 0..<2 {
            let token = clientToken()
            guard let url = URL(string: "https://open.douyin.com/api/luna/v1/platform/search/?" + platformParams()) else { return [] }
            var headers = ["User-Agent": sdkUA]
            if let token = token, !token.isEmpty { headers["access-token"] = token }
            guard let j = HTTP.json(url, method: "POST", headers: headers, jsonBody: body, timeout: 45) else { continue }
            let errNo = j["err_no"] as? Int ?? -1
            if errNo != 0 {
                if attempt == 0 { lock.lock(); cachedToken = nil; lock.unlock(); continue }
                return []
            }
            var out: [Candidate] = []
            if let data = j["data"] as? [String: Any],
               let groups = data["result_groups"] as? [[String: Any]] {
                for g in groups {
                    let items = g["data"] as? [[String: Any]] ?? []
                    for it in items {
                        guard let entity = it["entity"] as? [String: Any],
                              let track = entity["track"] as? [String: Any] else { continue }
                        let bi = track["base_info"] as? [String: Any] ?? [:]
                        let ri = track["related_info"] as? [String: Any] ?? [:]
                        guard let id = bi["id"] as? String, !id.isEmpty else { continue }
                        let name = bi["name"] as? String ?? ""
                        let dur = (bi["duration_ms"] as? Double) ?? Double(bi["duration_ms"] as? Int ?? 0)
                        let artists = (ri["artist_links"] as? [[String: Any]] ?? []).compactMap { $0["name"] as? String }
                        out.append(Candidate(id: id, title: name, artists: artists, durationMs: dur))
                    }
                }
            }
            return out
        }
        return []
    }

    /// Streaming fetch: the seo_track response can be slow, but the lyric object arrives early.
    static func lyric(trackId: String, completion: @escaping (RawLyric?) -> Void) {
        let fetcher = SodaStreamFetcher()
        fetcher.start(trackId: trackId, completion: completion)
    }
}

final class SodaStreamFetcher: NSObject, URLSessionDataDelegate {
    private var session: URLSession!
    private var buffer = Data()
    private var completion: ((RawLyric?) -> Void)?
    private var finished = false
    private var timeoutItem: DispatchWorkItem?
    private let lock = NSLock()

    func start(trackId: String, completion: @escaping (RawLyric?) -> Void) {
        self.completion = completion
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 30
        cfg.timeoutIntervalForResource = 60
        cfg.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        session = URLSession(configuration: cfg, delegate: self, delegateQueue: OperationQueue())
        var comps = URLComponents(string: "https://beta-luna.douyin.com/luna/h5/seo_track")!
        comps.queryItems = [
            .init(name: "device_platform", value: "web"),
            .init(name: "track_id", value: trackId)
        ]
        guard let url = comps.url else { finish(nil); return }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: 30)
        req.setValue(SodaProvider.webUA, forHTTPHeaderField: "User-Agent")
        session.dataTask(with: req).resume()

        let item = DispatchWorkItem { [weak self] in self?.finishFromBuffer() }
        timeoutItem = item
        DispatchQueue.global().asyncAfter(deadline: .now() + 22, execute: item)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        lock.lock(); buffer.append(data); lock.unlock()
        if let raw = Self.extractLyric(from: buffer) { finish(raw) }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        finishFromBuffer()
    }

    private func finishFromBuffer() {
        lock.lock(); let buf = buffer; lock.unlock()
        finish(Self.extractLyric(from: buf))
    }

    private func finish(_ raw: RawLyric?) {
        lock.lock()
        if finished { lock.unlock(); return }
        finished = true
        let cb = completion
        completion = nil
        lock.unlock()
        timeoutItem?.cancel()
        session?.invalidateAndCancel()
        cb?(raw)
    }

    /// Extract the (complete) "lyric" object from a possibly-partial response body.
    static func extractLyric(from data: Data) -> RawLyric? {
        guard !data.isEmpty else { return nil }
        let s = String(decoding: data, as: UTF8.self)
        guard let keyRange = s.range(of: "\"lyric\"") else { return nil }
        guard let braceStart = s[keyRange.upperBound...].firstIndex(of: "{") else { return nil }
        var depth = 0
        var inString = false
        var escaped = false
        var endIndex: String.Index?
        var i = braceStart
        while i < s.endIndex {
            let c = s[i]
            if inString {
                if escaped { escaped = false }
                else if c == "\\" { escaped = true }
                else if c == "\"" { inString = false }
            } else {
                if c == "\"" { inString = true }
                else if c == "{" { depth += 1 }
                else if c == "}" {
                    depth -= 1
                    if depth == 0 { endIndex = s.index(after: i); break }
                }
            }
            i = s.index(after: i)
        }
        guard let end = endIndex else { return nil }
        let jsonStr = String(s[braceStart..<end])
        guard let obj = (try? JSONSerialization.jsonObject(with: Data(jsonStr.utf8))) as? [String: Any] else { return nil }
        let type = obj["type"] as? String ?? ""
        let content = obj["content"] as? String ?? ""
        var trans: String?
        if let tr = obj["translations"] as? [String: Any] {
            if let cn = tr["cn"] as? String, !cn.isEmpty { trans = cn }
            else { trans = tr.values.compactMap { $0 as? String }.first { !$0.isEmpty } }
        }
        if content.isEmpty && (trans == nil || trans?.isEmpty == true) { return nil }
        if type == "krc" || type.isEmpty {
            return RawLyric(lrc: nil, trans: trans, roma: nil, verbatim: content, verbatimKind: "krc")
        }
        return RawLyric(lrc: content, trans: trans, roma: nil, verbatim: nil, verbatimKind: nil)
    }
}