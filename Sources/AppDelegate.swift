import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private let monitor = MediaRemoteMonitor()
    private var server: HTTPServer!
    private var timer: Timer?
    private var polling = false
    private(set) var port: UInt16 = 17860
    private var trackItem: NSMenuItem!
    private var lyricItem: NSMenuItem!
    private var hideItem: NSMenuItem!
    private var leadItem: NSMenuItem!
    private var platformLeadItem: NSMenuItem!
    private var overlayHTML: Data?
    private var panelHTML: Data?
    private var control: ControlWindowController?

    // MARK: - Lifecycle

    func applicationDidFinishLaunching(_ notification: Notification) {
        loadResources()
        startServer()
        // v1.3.1：作为普通应用运行 —— 出现在程序坞、⌘Tab 切换器与顶部应用菜单栏；同时保留菜单栏 ♪ 状态项
        NSApp.setActivationPolicy(.regular)
        setupMainMenu()
        setupStatusItem()
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            self?.poll()
        }
        if let t = timer { RunLoop.main.add(t, forMode: .common) }
        poll()
        control = ControlWindowController()
        control?.show(port: port)
    }

    private func loadResources() {
        overlayHTML = loadResource("overlay.html", fallbacks: ["overlay_v3.html", "overlay_v2.html"])
        panelHTML = loadResource("panel.html", fallbacks: [])
    }

    private func loadResource(_ name: String, fallbacks: [String]) -> Data? {
        var candidates: [String] = []
        if let r = Bundle.main.resourcePath { candidates.append(r + "/" + name) }
        let exeDir = (Bundle.main.executablePath as NSString?)?.deletingLastPathComponent ?? ""
        let resDir = (exeDir as NSString).deletingLastPathComponent + "/Resources/"
        for f in [name] + fallbacks { candidates.append(resDir + f) }
        for f in [name] + fallbacks { candidates.append(FileManager.default.currentDirectoryPath + "/Resources/" + f) }
        for p in candidates {
            if let d = try? Data(contentsOf: URL(fileURLWithPath: p)), !d.isEmpty {
                return d
            }
        }
        return nil
    }

    private func startServer() {
        server = HTTPServer { [weak self] method, target, body in
            guard let self = self else { return HTTPResponse(status: 500, body: Data("closed".utf8)) }
            return self.route(method: method, target: target, body: body)
        }
        let preferred = UInt16(UserDefaults.standard.object(forKey: "port") as? Int ?? 17860)
        if let bound = server.start(preferred: preferred) {
            port = bound
        } else {
            port = 0
        }
    }

    // MARK: - Routing

    private func jsonResponse(_ obj: Any, status: Int = 200) -> HTTPResponse {
        let data = (try? JSONSerialization.data(withJSONObject: obj)) ?? Data("{}".utf8)
        return HTTPResponse(status: status, contentType: "application/json; charset=utf-8", body: data)
    }

    private func route(method: String, target: String, body: Data) -> HTTPResponse {
        var path = target
        var query = ""
        if let q = target.firstIndex(of: "?") {
            path = String(target[..<q])
            query = String(target[target.index(after: q)...])
        }
        let queryItems = URLComponents(string: "http://x/?" + query)?.queryItems ?? []

        // ---- POST API（控制台使用） ----
        if method == "POST" {
            let json = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] ?? [:]
            switch path {
            case "/api/style":
                if Prefs.shared.replaceStyle(with: body) {
                    return jsonResponse(["ok": true, "style": Prefs.shared.styleDict()])
                }
                return jsonResponse(["ok": false, "error": "bad style json"], status: 400)
            case "/api/style/reset":
                Prefs.shared.resetStyle()
                return jsonResponse(["ok": true, "style": Prefs.shared.styleDict()])
            case "/api/platforms":
                if let arr = json["enabled"] as? [String] {
                    let set = Set(arr).intersection(Prefs.allPlatformIds)
                    Prefs.shared.enabledPlatforms = set
                }
                if let other = json["otherPlayers"] as? Bool {
                    Prefs.shared.otherPlayers = other
                }
                LyricService.shared.platformsChanged()
                return jsonResponse(["ok": true, "enabledPlatforms": Array(Prefs.shared.enabledPlatforms).sorted(), "otherPlayers": Prefs.shared.otherPlayers])
            case "/api/font/import":
                guard let name = json["name"] as? String, let b64 = json["data"] as? String,
                      let data = Data(base64Encoded: b64, options: .ignoreUnknownCharacters) else {
                    return jsonResponse(["ok": false, "error": "bad font payload"], status: 400)
                }
                guard let file = FontStore.shared.add(name: name, data: data) else {
                    return jsonResponse(["ok": false, "error": "unsupported or too large font"], status: 400)
                }
                let family = (file as NSString).deletingPathExtension
                return jsonResponse(["ok": true, "file": file, "family": family, "fonts": FontStore.shared.list()])
            case "/api/font/remove":
                if let name = json["name"] as? String { FontStore.shared.remove(name: name) }
                return jsonResponse(["ok": true, "fonts": FontStore.shared.list()])
            case "/api/lead":
                if let v = json["global"] as? Double { LyricService.shared.setGlobalLead(v) }
                return jsonResponse(["ok": true, "leadGlobal": LyricService.shared.leadSec])
            case "/api/lead/platform":
                let p = (json["platform"] as? String) ?? ""
                guard !p.isEmpty else { return jsonResponse(["ok": false], status: 400) }
                if let v = json["value"] as? Double {
                    LyricService.shared.setPlatformLead(v, platform: p)
                } else if json["reset"] as? Bool == true {
                    LyricService.shared.resetPlatformLead(platform: p)
                }
                return jsonResponse(["ok": true, "leadPlatform": LyricService.shared.platformLead(for: p)])
            case "/api/rematch":
                LyricService.shared.reResolve()
                return jsonResponse(["ok": true])
            default:
                return jsonResponse(["ok": false, "error": "unknown api"], status: 404)
            }
        }

        // ---- GET ----
        if path == "/debug/sim" {
            var np = NowPlaying()
            let comps = URLComponents(string: "http://x/?" + query)
            let items = comps?.queryItems ?? []
            np.title = items.first(where: { $0.name == "title" })?.value ?? ""
            np.artist = items.first(where: { $0.name == "artist" })?.value ?? ""
            np.album = items.first(where: { $0.name == "album" })?.value ?? ""
            np.duration = Double(items.first(where: { $0.name == "duration" })?.value ?? "0") ?? 0
            let plat = items.first(where: { $0.name == "platform" })?.value ?? "netease"
            switch plat {
            case "qq": np.bundleId = "com.tencent.QQMusicMac"; np.appName = "QQ音乐"
            case "soda": np.bundleId = "com.soda.music"; np.appName = "汽水音乐"
            default: np.bundleId = "com.netease.163music"; np.appName = "网易云音乐"
            }
            np.playing = false
            np.rate = 0
            np.elapsed = 0
            np.timestamp = Date().timeIntervalSince1970
            LyricService.shared.simulate(np)
            return jsonResponse(["ok": true])
        }
        switch path {
        case "/", "/overlay", "/index.html":
            let html = overlayHTML ?? Data("<html><body style='background:transparent'>overlay.html missing</body></html>".utf8)
            return HTTPResponse(contentType: "text/html; charset=utf-8", body: html)
        case "/panel":
            if let p = panelHTML {
                return HTTPResponse(contentType: "text/html; charset=utf-8", body: p)
            }
            return HTTPResponse(status: 404, body: Data("panel.html missing".utf8))
        case "/state":
            return HTTPResponse(contentType: "application/json; charset=utf-8", body: LyricService.shared.stateData())
        case "/font.css":
            let css = FontStore.shared.css()
            return HTTPResponse(contentType: "text/css; charset=utf-8", body: Data(css.utf8))
        case "/font":
            let name = queryItems.first(where: { $0.name == "name" })?.value ?? ""
            guard let data = FontStore.shared.data(for: name) else {
                return HTTPResponse(status: 404, body: Data("font not found".utf8))
            }
            let ext = (name as NSString).pathExtension.lowercased()
            let ct: String
            switch ext {
            case "otf": ct = "font/otf"
            case "ttc": ct = "font/collection"
            case "woff2": ct = "font/woff2"
            case "woff": ct = "font/woff"
            default: ct = "font/ttf"
            }
            return HTTPResponse(contentType: ct, body: data)
        case "/api/fonts":
            return jsonResponse(["fonts": FontStore.shared.list()])
        case "/debug":
            let summary = LyricService.shared.menuSummary()
            var d: [String: Any] = ["port": Int(port), "track": summary.track, "lyric": summary.lyric, "platform": summary.platform, "platformLead": summary.platform.isEmpty ? 0 : LyricService.shared.platformLead(for: summary.platform), "globalLead": LyricService.shared.leadSec, "reader": monitor.useAdapter ? "adapter" : "direct"]
            return jsonResponse(d)
        case "/favicon.ico", "/appicon.png":
            if path == "/appicon.png", let d = loadResource("AppIcon-1024.png", fallbacks: []) {
                return HTTPResponse(contentType: "image/png", body: d)
            }
            return HTTPResponse(contentType: "image/x-icon", body: Data())
        default:
            return HTTPResponse(status: 404, body: Data("not found".utf8))
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        control?.show(port: port)
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    private var aboutWindow: NSWindow?

    @objc private func showAbout() {
        if aboutWindow == nil { aboutWindow = makeAboutWindow() }
        aboutWindow?.center()
        aboutWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func openGitHub() {
        if let u = URL(string: "https://github.com/YorkeSun") { NSWorkspace.shared.open(u) }
    }

    /// v0.3.2：独立「关于」页面（图标 + 制作人 + 致谢 + 献给对象）
    private func makeAboutWindow() -> NSWindow {
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 440, height: 470),
                         styleMask: [.titled, .closable], backing: .buffered, defer: false)
        w.title = "关于 直播歌词伴侣"
        w.appearance = NSAppearance(named: .darkAqua)
        w.isReleasedWhenClosed = false
        w.backgroundColor = NSColor(calibratedRed: 0.055, green: 0.063, blue: 0.086, alpha: 1)

        let root = NSStackView()
        root.orientation = .vertical
        root.alignment = .centerX
        root.spacing = 10
        root.edgeInsets = NSEdgeInsets(top: 26, left: 28, bottom: 22, right: 28)
        root.translatesAutoresizingMaskIntoConstraints = false
        w.contentView?.addSubview(root)
        if let cv = w.contentView {
            NSLayoutConstraint.activate([
                root.leadingAnchor.constraint(equalTo: cv.leadingAnchor),
                root.trailingAnchor.constraint(equalTo: cv.trailingAnchor),
                root.topAnchor.constraint(equalTo: cv.topAnchor),
                root.bottomAnchor.constraint(equalTo: cv.bottomAnchor)
            ])
        }

        let icon = NSImageView()
        icon.image = NSApp.applicationIconImage
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([icon.widthAnchor.constraint(equalToConstant: 104), icon.heightAnchor.constraint(equalToConstant: 104)])
        root.addArrangedSubview(icon)

        func label(_ s: String, _ size: CGFloat, _ weight: NSFont.Weight, _ color: NSColor) -> NSTextField {
            let l = NSTextField(labelWithString: s)
            l.font = NSFont.systemFont(ofSize: size, weight: weight)
            l.textColor = color
            l.alignment = .center
            l.maximumNumberOfLines = 0
            l.lineBreakMode = .byWordWrapping
            return l
        }
        root.addArrangedSubview(label("直播歌词伴侣", 22, .bold, .white))
        root.addArrangedSubview(label("LIVE LYRICS COMPANION · v0.3.3", 11, .medium, NSColor(white: 0.55, alpha: 1)))

        let spacer1 = NSView(); spacer1.translatesAutoresizingMaskIntoConstraints = false
        spacer1.heightAnchor.constraint(equalToConstant: 6).isActive = true
        root.addArrangedSubview(spacer1)

        let makerRow = NSStackView(); makerRow.orientation = .horizontal; makerRow.spacing = 4; makerRow.alignment = .centerY
        makerRow.addArrangedSubview(label("制作人：Yorke Sun", 13.5, .semibold, NSColor(white: 0.92, alpha: 1)))
        let linkBtn = NSButton(title: "github.com/YorkeSun", target: self, action: #selector(openGitHub))
        linkBtn.isBordered = false
        linkBtn.contentTintColor = NSColor(calibratedRed: 0.48, green: 0.64, blue: 1.0, alpha: 1)
        linkBtn.font = NSFont.systemFont(ofSize: 13, weight: .medium)
        linkBtn.setContentHuggingPriority(.required, for: .horizontal)
        makerRow.addArrangedSubview(linkBtn)
        root.addArrangedSubview(makerRow)

        root.addArrangedSubview(label("使用 豆包工作；DeepSeek 4.1 Flash 制作", 13, .regular, NSColor(white: 0.86, alpha: 1)))
        root.addArrangedSubview(label("鸣谢 豆包工作 与 DeepSeek 4.1 Flash —— 做到现在都没花钱", 12, .regular, NSColor(white: 0.62, alpha: 1)))

        let spacer2 = NSView(); spacer2.translatesAutoresizingMaskIntoConstraints = false
        spacer2.heightAnchor.constraint(equalToConstant: 4).isActive = true
        root.addArrangedSubview(spacer2)

        root.addArrangedSubview(label("为「弹琴的云雀」开发", 14, .semibold, NSColor(calibratedRed: 1.0, green: 0.86, blue: 0.42, alpha: 1)))

        return w
    }

    private func setupMainMenu() {
        let main = NSMenu()

        // 应用菜单（顶部最左侧显示「直播歌词伴侣」）
        let appItem = NSMenuItem()
        main.addItem(appItem)
        let appMenu = NSMenu(title: "直播歌词伴侣")
        // v0.3.2：关于页从独立窗口打开后再进「关于」菜单项，确保关于菜单可用
        appMenu.addItem(makeItem("关于直播歌词伴侣", #selector(showAbout), ""))
        appMenu.addItem(.separator())
        appMenu.addItem(makeItem("打开控制台…", #selector(showControl), ","))
        let hideLyric = makeItem("隐藏 / 显示歌词", #selector(toggleHide), "h")
        hideLyric.keyEquivalentModifierMask = [.command, .shift]
        appMenu.addItem(hideLyric)
        appMenu.addItem(.separator())
        appMenu.addItem(NSMenuItem(title: "隐藏直播歌词伴侣", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h"))
        appMenu.addItem(NSMenuItem(title: "退出直播歌词伴侣", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        appItem.submenu = appMenu

        // 歌词菜单
        let lyricTop = NSMenuItem()
        main.addItem(lyricTop)
        let lyricMenu = NSMenu(title: "歌词")
        lyricMenu.addItem(makeItem("打开控制台…", #selector(showControl), ","))
        lyricMenu.addItem(makeItem("重新匹配歌词", #selector(reResolve), "r"))
        let hideItem2 = makeItem("隐藏 / 显示歌词", #selector(toggleHide), "h")
        hideItem2.keyEquivalentModifierMask = [.command, .shift]
        lyricMenu.addItem(hideItem2)
        lyricMenu.addItem(.separator())
        lyricMenu.addItem(makeItem("复制浏览器源地址（OBS / 直播姬 / 抖音直播伴侣通用）", #selector(copyOBSAddress), "c"))
        lyricMenu.addItem(makeItem("在浏览器中预览歌词", #selector(openPreview), "o"))
        lyricMenu.addItem(.separator())
        lyricMenu.addItem(makeItem("歌词提前 0.3 秒", #selector(leadAhead), "]"))
        lyricMenu.addItem(makeItem("歌词延后 0.3 秒", #selector(leadBehind), "["))
        lyricMenu.addItem(makeItem("全局偏移归零", #selector(resetLead), "0"))
        lyricMenu.addItem(makeItem("当前平台偏移还原默认", #selector(resetPlatformLead), ""))
        lyricTop.submenu = lyricMenu

        // 窗口菜单
        let winTop = NSMenuItem()
        main.addItem(winTop)
        let winMenu = NSMenu(title: "窗口")
        winMenu.addItem(makeItem("打开控制台", #selector(showControl), ""))
        winMenu.addItem(NSMenuItem(title: "最小化", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m"))
        winMenu.addItem(NSMenuItem(title: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"))
        winTop.submenu = winMenu

        NSApp.mainMenu = main
    }

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.title = "♪"
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false

        let titleItem = NSMenuItem(title: "直播歌词伴侣", action: nil, keyEquivalent: "")
        titleItem.isEnabled = false
        menu.addItem(titleItem)

        menu.addItem(makeItem("打开控制台…", #selector(showControl), ","))
        menu.addItem(.separator())

        trackItem = NSMenuItem(title: "当前无播放", action: nil, keyEquivalent: "")
        trackItem.isEnabled = false
        menu.addItem(trackItem)

        lyricItem = NSMenuItem(title: "歌词：—", action: nil, keyEquivalent: "")
        lyricItem.isEnabled = false
        menu.addItem(lyricItem)

        hideItem = makeItem("隐藏歌词", #selector(toggleHide), "h")
        hideItem.keyEquivalentModifierMask = [.command, .shift]
        menu.addItem(hideItem)

        menu.addItem(.separator())

        menu.addItem(makeItem("重新匹配歌词", #selector(reResolve), "r"))
        menu.addItem(makeItem("歌词提前 0.3 秒", #selector(leadAhead), "]"))
        menu.addItem(makeItem("歌词延后 0.3 秒", #selector(leadBehind), "["))
        leadItem = NSMenuItem(title: "全局偏移：+0.00 秒", action: nil, keyEquivalent: "")
        leadItem.isEnabled = false
        menu.addItem(leadItem)
        menu.addItem(makeItem("全局偏移归零", #selector(resetLead), "0"))

        menu.addItem(makeItem("当前平台歌词提前 0.3 秒", #selector(leadAheadPlatform), ""))
        menu.addItem(makeItem("当前平台歌词延后 0.3 秒", #selector(leadBehindPlatform), ""))
        platformLeadItem = NSMenuItem(title: "当前平台偏移：+0.00 秒", action: nil, keyEquivalent: "")
        platformLeadItem.isEnabled = false
        menu.addItem(platformLeadItem)
        menu.addItem(makeItem("当前平台偏移还原默认", #selector(resetPlatformLead), ""))

        menu.addItem(.separator())

        menu.addItem(makeItem("复制浏览器源地址（OBS / 直播姬通用）", #selector(copyOBSAddress), "c"))
        menu.addItem(makeItem("在浏览器中预览歌词", #selector(openPreview), "o"))

        menu.addItem(.separator())
        menu.addItem(makeItem("退出直播歌词伴侣", #selector(quitApp), "q"))

        statusItem.menu = menu
        refresh()
    }

    private func makeItem(_ title: String, _ action: Selector, _ key: String) -> NSMenuItem {
        let it = NSMenuItem(title: title, action: action, keyEquivalent: key)
        it.target = self
        return it
    }

    // MARK: - Polling

    private func poll() {
        if polling { return }
        polling = true
        DispatchQueue.global(qos: .userInteractive).async { [weak self] in
            guard let self = self else { return }
            let np = self.monitor.fetch()
            DispatchQueue.main.async {
                self.polling = false
                LyricService.shared.update(np)
                self.refresh()
            }
        }
    }

    private func refresh() {
        let s = LyricService.shared.menuSummary()
        if trackItem != nil { trackItem.title = s.track }
        if lyricItem != nil { lyricItem.title = s.lyric }
        if leadItem != nil { leadItem.title = String(format: "全局偏移：%+.2f 秒", LyricService.shared.leadSec) }
        if hideItem != nil { hideItem.title = Prefs.shared.style.hidden ? "显示歌词" : "隐藏歌词" }
        if platformLeadItem != nil {
            let plat = s.platform
            let name: String
            switch plat {
            case "netease": name = "网易云"
            case "qq": name = "QQ 音乐"
            case "soda": name = "汽水音乐"
            case "other": name = "其他播放器"
            default: name = "无播放"
            }
            let pLead = plat.isEmpty ? 0 : LyricService.shared.platformLead(for: plat)
            platformLeadItem.title = String(format: "当前平台（%@）偏移：%+.2f 秒", name, pLead)
        }
        if let btn = statusItem?.button {
            // 菜单栏直接滚动当前歌词行（Lyrimuse / LyricsX 同类能力）；没歌词时退回歌名
            if Prefs.shared.style.hidden {
                btn.title = "♪ 已隐藏"
            } else if let line = LyricService.shared.currentLineText(), !line.isEmpty {
                btn.title = "♪ " + String(line.prefix(16))
            } else if s.track == "当前无播放" {
                btn.title = "♪"
            } else {
                btn.title = "♪ " + String(s.track.prefix(10))
            }
        }
    }

    func menuWillOpen(_ menu: NSMenu) {
        refresh()
    }

    // MARK: - Menu actions

    @objc private func showControl() {
        control?.show(port: port)
    }

    @objc private func toggleHide() {
        Prefs.shared.style.hidden.toggle()
        refresh()
    }

    @objc private func reResolve() {
        LyricService.shared.reResolve()
        refresh()
    }

    @objc private func leadAhead() {
        LyricService.shared.adjustLead(by: 0.3)
        refresh()
    }

    @objc private func leadBehind() {
        LyricService.shared.adjustLead(by: -0.3)
        refresh()
    }

    @objc private func resetLead() {
        LyricService.shared.resetLead()
        refresh()
    }

    @objc private func leadAheadPlatform() {
        let p = LyricService.shared.currentPlatform()
        if !p.isEmpty { LyricService.shared.adjustPlatformLead(by: 0.3, platform: p) }
        refresh()
    }

    @objc private func leadBehindPlatform() {
        let p = LyricService.shared.currentPlatform()
        if !p.isEmpty { LyricService.shared.adjustPlatformLead(by: -0.3, platform: p) }
        refresh()
    }

    @objc private func resetPlatformLead() {
        let p = LyricService.shared.currentPlatform()
        if !p.isEmpty { LyricService.shared.resetPlatformLead(platform: p) }
        refresh()
    }

    @objc private func copyOBSAddress() {
        let url = "http://127.0.0.1:\(port)/overlay"
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(url, forType: .string)
    }

    @objc private func openPreview() {
        let urlStr = "http://127.0.0.1:\(port)/overlay"
        if let u = URL(string: urlStr) {
            NSWorkspace.shared.open(u)
        }
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}
