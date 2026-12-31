import AppKit
import WebKit

/// v1.2.0：控制台改为本地网页 UI（/panel），窗口内嵌 WKWebView。
/// 页面通过 /api/* 读写样式、偏移与平台开关，所有界面改动自由扩展，无需改动 AppKit 布局代码。
final class ControlWindowController: NSObject, NSWindowDelegate, WKNavigationDelegate, WKScriptMessageHandler {
    private var window: NSWindow?
    private var webView: WKWebView?
    private var loadedPort: UInt16 = 0

    /// v1.3.0：JS → 原生桥（WKWebView 默认不处理 window.open，必须由原生用系统默认浏览器打开）
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == "lb", let body = message.body as? [String: Any] else { return }
        let type = (body["type"] as? String) ?? ""
        if type == "open", let s = body["url"] as? String, let u = URL(string: s),
           let scheme = u.scheme?.lowercased(), scheme == "http" || scheme == "https" {
            NSWorkspace.shared.open(u)
        } else if type == "reloadPanel", let wv = webView, let u = wv.url {
            wv.load(URLRequest(url: u))
        }
    }

    func show(port: UInt16) {
        if window == nil {
            let w = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 1240, height: 820),
                styleMask: [.titled, .closable, .miniaturizable, .resizable],
                backing: .buffered, defer: false
            )
            w.title = "直播歌词伴侣 · 控制台"
            w.minSize = NSSize(width: 1020, height: 680)
            w.appearance = NSAppearance(named: .darkAqua)
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.backgroundColor = NSColor(calibratedRed: 0.055, green: 0.063, blue: 0.086, alpha: 1)

            let cfg = WKWebViewConfiguration()
            cfg.preferences.setValue(true, forKey: "developerExtrasEnabled")
            let ucc = WKUserContentController()
            ucc.add(self, name: "lb")
            cfg.userContentController = ucc
            let wv = WKWebView(frame: w.contentView!.bounds, configuration: cfg)
            wv.autoresizingMask = [.width, .height]
            wv.navigationDelegate = self
            wv.setValue(false, forKey: "drawsBackground")
            w.contentView?.addSubview(wv)
            self.webView = wv
            self.window = w
            w.center()
        }
        guard let w = window else { return }
        if let wv = webView, loadedPort != port || wv.url == nil {
            loadedPort = port
            if let u = URL(string: "http://127.0.0.1:\(port)/panel") {
                wv.load(URLRequest(url: u))
            }
        }
        w.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func windowDidBecomeKey(_ notification: Notification) {
        // 每次回到窗口时刷新一次页面数据（页面自身有轮询，这里只在首次加载失败时兜底）
        if let wv = webView, wv.url == nil, loadedPort != 0, let u = URL(string: "http://127.0.0.1:\(loadedPort)/panel") {
            wv.load(URLRequest(url: u))
        }
    }
}
