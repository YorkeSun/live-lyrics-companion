import Foundation
import AppKit

private typealias MRGetInfoFn = @convention(c) (DispatchQueue, @escaping ([String: Any]) -> Void) -> Void
private typealias MRGetPIDFn = @convention(c) (DispatchQueue, @escaping (Int32) -> Void) -> Void

/// Reads the system-wide "Now Playing" info via the private MediaRemote framework.
/// If the in-process call is blocked (empty replies), falls back to the bundled perl adapter.
final class MediaRemoteMonitor {
    private var getInfo: MRGetInfoFn?
    private var getPID: MRGetPIDFn?
    private let queue = DispatchQueue(label: "lyricbridge.mediaremote")
    private(set) var useAdapter = false
    private let adapterDir: String?

    init() {
        let path = "/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote"
        if let h = dlopen(path, RTLD_NOW) {
            if let sym = dlsym(h, "MRMediaRemoteGetNowPlayingInfo") {
                getInfo = unsafeBitCast(sym, to: MRGetInfoFn.self)
            }
            if let sym = dlsym(h, "MRMediaRemoteGetNowPlayingApplicationPID") {
                getPID = unsafeBitCast(sym, to: MRGetPIDFn.self)
            }
        }
        // Locate bundled adapter (Resources/mediaremote-adapter.pl + MediaRemoteAdapter.framework)
        var dir: String?
        if let r = Bundle.main.resourcePath,
           FileManager.default.fileExists(atPath: r + "/mediaremote-adapter.pl"),
           FileManager.default.fileExists(atPath: r + "/MediaRemoteAdapter.framework/MediaRemoteAdapter") {
            dir = r
        } else {
            let exeDir = (Bundle.main.executablePath as NSString?)?.deletingLastPathComponent ?? ""
            let parent = (exeDir as NSString).deletingLastPathComponent
            let r = parent + "/Resources"
            if FileManager.default.fileExists(atPath: r + "/mediaremote-adapter.pl"),
               FileManager.default.fileExists(atPath: r + "/MediaRemoteAdapter.framework/MediaRemoteAdapter") {
                dir = r
            }
        }
        adapterDir = dir
    }

    /// 适配器是否已被判定为不可用（例如随包 framework 的架构与本机不匹配）
    private var adapterBroken = false

    /// Synchronous fetch. Returns nil when nothing is registered in system Now Playing.
    /// The bundled perl adapter is preferred whenever it is available, but it is only an
    /// aid: when it cannot run (e.g. its framework is a thin arm64 binary on an Intel Mac),
    /// fall back to the in-process MediaRemote read instead of reporting "no playback".
    func fetch() -> NowPlaying? {
        if adapterDir != nil, !adapterBroken {
            useAdapter = true
            if let np = fetchViaAdapter() { return np }
            if !adapterBroken { return nil }   // 适配器可用，只是当前没有在播放
            // 适配器不可用（如框架架构不匹配），退回进程内直连
        }
        useAdapter = false
        return fetchDirect()
    }

    private func fetchDirect() -> NowPlaying? {
        guard let fn = getInfo else { return nil }
        let sem = DispatchSemaphore(value: 0)
        var info: [String: Any] = [:]
        fn(queue) { d in
            info = d
            sem.signal()
        }
        if sem.wait(timeout: .now() + 3) == .timedOut { return nil }
        guard !info.isEmpty else { return nil }

        var np = NowPlaying()
        np.title = info["kMRMediaRemoteNowPlayingInfoTitle"] as? String ?? ""
        np.artist = info["kMRMediaRemoteNowPlayingInfoArtist"] as? String ?? ""
        np.album = info["kMRMediaRemoteNowPlayingInfoAlbum"] as? String ?? ""
        np.duration = Self.doubleValue(info["kMRMediaRemoteNowPlayingInfoDuration"])
        np.elapsed = Self.doubleValue(info["kMRMediaRemoteNowPlayingInfoElapsedTime"])
        np.rate = Self.doubleValue(info["kMRMediaRemoteNowPlayingInfoPlaybackRate"])
        np.playing = np.rate > 0.001

        if let ts = info["kMRMediaRemoteNowPlayingInfoTimestamp"] as? Date {
            np.timestamp = ts.timeIntervalSince1970
        } else if let ts = info["kMRMediaRemoteNowPlayingInfoTimestamp"] as? NSNumber {
            let v = ts.doubleValue
            if v > 1e12 { np.timestamp = v / 1000.0 }
            else if v > 1e9 { np.timestamp = v }
        }

        if let pfn = getPID {
            let sem2 = DispatchSemaphore(value: 0)
            var pid: Int32 = 0
            pfn(queue) { p in
                pid = p
                sem2.signal()
            }
            _ = sem2.wait(timeout: .now() + 2)
            if pid > 0, let app = NSRunningApplication(processIdentifier: pid) {
                np.bundleId = app.bundleIdentifier ?? ""
                np.appName = app.localizedName ?? ""
            }
        }
        return np
    }

    private static func doubleValue(_ v: Any?) -> Double {
        if let d = v as? Double { return d }
        if let n = v as? NSNumber { return n.doubleValue }
        return 0
    }

    private func fetchViaAdapter() -> NowPlaying? {
        guard let dir = adapterDir else { return nil }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        p.arguments = [dir + "/mediaremote-adapter.pl", dir + "/MediaRemoteAdapter.framework", "get"]
        let out = Pipe()
        let err = Pipe()
        p.standardOutput = out
        p.standardError = err
        do { try p.run() } catch { adapterBroken = true; return nil }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        let errData = err.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        if let e = String(data: errData, encoding: .utf8),
           e.contains("Failed to load framework") || e.contains("can't be loaded") {
            adapterBroken = true
            return nil
        }
        guard let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any], !obj.isEmpty else { return nil }
        guard let title = obj["title"] as? String, !title.isEmpty else { return nil }
        var np = NowPlaying()
        np.title = title
        np.artist = obj["artist"] as? String ?? ""
        np.album = obj["album"] as? String ?? ""
        np.duration = Self.doubleValue(obj["duration"])
        np.elapsed = Self.doubleValue(obj["elapsedTime"])
        np.rate = Self.doubleValue(obj["playbackRate"])
        np.playing = (obj["playing"] as? Bool) ?? (np.rate > 0.001)
        np.bundleId = obj["bundleIdentifier"] as? String ?? ""
        if let ts = obj["timestamp"] as? String {
            let f = ISO8601DateFormatter()
            f.formatOptions = [.withInternetDateTime]
            if let d = f.date(from: ts) { np.timestamp = d.timeIntervalSince1970 }
            else {
                let f2 = ISO8601DateFormatter()
                f2.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
                if let d = f2.date(from: ts) { np.timestamp = d.timeIntervalSince1970 }
            }
        }
        if np.appName.isEmpty, !np.bundleId.isEmpty,
           let app = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == np.bundleId }) {
            np.appName = app.localizedName ?? ""
        }
        return np
    }
}
