import Foundation

enum HTTP {
    static let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"

    static let session: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 20
        cfg.timeoutIntervalForResource = 40
        cfg.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        return URLSession(configuration: cfg)
    }()

    static func request(_ url: URL, method: String = "GET", headers: [String: String] = [:], body: Data? = nil, timeout: TimeInterval = 20) -> (data: Data?, response: HTTPURLResponse?, error: Error?) {
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: timeout)
        req.httpMethod = method
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        if let body = body { req.httpBody = body }
        let sem = DispatchSemaphore(value: 0)
        var outData: Data?
        var outResp: HTTPURLResponse?
        var outErr: Error?
        let task = session.dataTask(with: req) { data, resp, err in
            outData = data
            outResp = resp as? HTTPURLResponse
            outErr = err
            sem.signal()
        }
        task.resume()
        _ = sem.wait(timeout: .now() + timeout + 10)
        if outData == nil && outErr == nil { outErr = NSError(domain: "LyricBridge", code: -1, userInfo: [NSLocalizedDescriptionKey: "timeout"]) }
        return (outData, outResp, outErr)
    }

    static func json(_ url: URL, method: String = "GET", headers: [String: String] = [:], body: Data? = nil, timeout: TimeInterval = 20) -> [String: Any]? {
        let r = request(url, method: method, headers: headers, body: body, timeout: timeout)
        guard let d = r.data, !d.isEmpty else { return nil }
        return (try? JSONSerialization.jsonObject(with: d)) as? [String: Any]
    }

    static func json(_ url: URL, method: String = "GET", headers: [String: String] = [:], jsonBody: [String: Any], timeout: TimeInterval = 20) -> [String: Any]? {
        guard let body = try? JSONSerialization.data(withJSONObject: jsonBody) else { return nil }
        var h = headers
        h["Content-Type"] = "application/json"
        return json(url, method: method, headers: h, body: body, timeout: timeout)
    }

    static func b64decode(_ s: String?) -> String? {
        guard let s = s, !s.isEmpty, let d = Data(base64Encoded: s) else { return nil }
        return String(data: d, encoding: .utf8)
    }

    static func formBody(_ params: [(String, String)]) -> Data {
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        return params.map { k, v in
            let ek = k.addingPercentEncoding(withAllowedCharacters: allowed) ?? k
            let ev = v.addingPercentEncoding(withAllowedCharacters: allowed) ?? v
            return "\(ek)=\(ev)"
        }.joined(separator: "&").data(using: .utf8) ?? Data()
    }

    static func percentEncode(_ s: String) -> String {
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        return s.addingPercentEncoding(withAllowedCharacters: allowed) ?? s
    }
}