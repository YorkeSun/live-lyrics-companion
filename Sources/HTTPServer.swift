import Foundation
import Network

struct HTTPResponse {
    var status: Int = 200
    var contentType: String = "text/plain; charset=utf-8"
    var body: Data = Data()
}

final class HTTPServer {
    private var listener: NWListener?
    private let queue = DispatchQueue(label: "lyricbridge.http")
    private let handler: (String, String, Data) -> HTTPResponse
    private(set) var port: UInt16 = 0

    init(handler: @escaping (String, String, Data) -> HTTPResponse) {
        self.handler = handler
    }

    /// Tries `preferred` and the following 19 ports. Returns the bound port, or nil.
    @discardableResult
    func start(preferred: UInt16) -> UInt16? {
        for p in Int(preferred)..<(Int(preferred) + 20) {
            guard let nwPort = NWEndpoint.Port(rawValue: UInt16(p)) else { continue }
            let params = NWParameters.tcp
            params.allowLocalEndpointReuse = true
            guard let l = try? NWListener(using: params, on: nwPort) else { continue }
            let sem = DispatchSemaphore(value: 0)
            var ready = false
            l.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    ready = true
                    sem.signal()
                case .failed, .cancelled:
                    sem.signal()
                default:
                    break
                }
            }
            l.newConnectionHandler = { [weak self] conn in
                self?.handle(conn)
            }
            l.start(queue: queue)
            _ = sem.wait(timeout: .now() + 2)
            if ready {
                listener = l
                port = UInt16(p)
                return port
            }
            l.stateUpdateHandler = nil
            l.cancel()
        }
        return nil
    }

    private func handle(_ conn: NWConnection) {
        conn.start(queue: queue)
        receive(conn, buffer: Data())
    }

    private func receive(_ conn: NWConnection, buffer: Data) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, error in
            guard let self = self else { return }
            var buf = buffer
            if let d = data { buf.append(d) }
            if let range = buf.range(of: Data("\r\n\r\n".utf8)) {
                let head = String(decoding: buf.subdata(in: 0..<range.lowerBound), as: UTF8.self)
                let headLines = head.components(separatedBy: "\r\n")
                let firstLine = headLines.first ?? ""
                let parts = firstLine.split(separator: " ")
                let method = parts.count >= 1 ? String(parts[0]) : "GET"
                let target = parts.count >= 2 ? String(parts[1]) : "/"
                var contentLength = 0
                for l in headLines.dropFirst() {
                    let lower = l.lowercased()
                    if lower.hasPrefix("content-length:") {
                        contentLength = Int(l.split(separator: ":", maxSplits: 1).last?.trimmingCharacters(in: .whitespaces) ?? "") ?? 0
                    }
                }
                let bodyStart = range.upperBound
                let have = buf.count - bodyStart
                if have >= contentLength || buf.count > 48 * 1024 * 1024 {
                    let body = buf.subdata(in: bodyStart..<min(buf.count, bodyStart + max(0, contentLength)))
                    self.respond(conn, method: method, target: target, body: body)
                    return
                }
            }
            if isComplete || error != nil || buf.count > 48 * 1024 * 1024 {
                conn.cancel()
                return
            }
            self.receive(conn, buffer: buf)
        }
    }

    private func respond(_ conn: NWConnection, method: String, target: String, body: Data) {
        if method == "OPTIONS" {
            let header = "HTTP/1.1 204 No Content\r\nAccess-Control-Allow-Origin: *\r\nAccess-Control-Allow-Methods: GET, POST, OPTIONS\r\nAccess-Control-Allow-Headers: Content-Type\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
            conn.send(content: Data(header.utf8), completion: .contentProcessed { _ in conn.cancel() })
            return
        }
        let resp = handler(method, target, body)
        let statusText: String
        switch resp.status {
        case 200: statusText = "OK"
        case 400: statusText = "Bad Request"
        case 404: statusText = "Not Found"
        case 405: statusText = "Method Not Allowed"
        default: statusText = "OK"
        }
        let header = "HTTP/1.1 \(resp.status) \(statusText)\r\nContent-Type: \(resp.contentType)\r\nContent-Length: \(resp.body.count)\r\nCache-Control: no-store\r\nAccess-Control-Allow-Origin: *\r\nConnection: close\r\n\r\n"
        var out = Data(header.utf8)
        out.append(resp.body)
        conn.send(content: out, completion: .contentProcessed { _ in
            conn.cancel()
        })
    }
}
