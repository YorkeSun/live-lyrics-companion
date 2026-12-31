import Foundation
import AppKit

/// 画面样式（从网页控制台编辑，通过 /state 下发给 OBS 叠层）
/// 所有字段带默认值并兼容旧版 styleConfig（缺字段按默认值补齐）。
struct StyleConfig: Codable, Equatable {
    // 主题与方向
    var theme: String = "simple"             // simple/glass/neon/ink/gold/retro/cyber/paper/sunset/mono/candy/stage
    var orientation: String = "landscape"    // landscape / portrait
    var vertical: Bool = false               // 竖排文字（writing-mode: vertical-rl）
    // 字体
    var font: String = "PingFang SC"
    var fontSize: Double = 58                // 主歌词字号（px，对应 1920 宽画布）
    var fontWeight: Int = 700                // 400/500/600/700/800/900
    var letterSpacing: Double = 0.02         // em
    var lineHeight: Double = 1.25
    var align: String = "center"             // left / center / right
    // 颜色与描边
    var sung: String = "#ffe066"             // 已唱色
    var unsung: String = "rgba(255,255,255,0.50)" // 未唱色
    var transColor: String = "rgba(255,255,255,0.88)" // 译文色
    var textOpacity: Double = 1.0            // 文字整体不透明度 0.2~1
    var strokeWidth: Double = 0              // 描边粗细（px @58px）
    var strokeColor: String = "#000000"
    var shadow: Double = 1.0                 // 投影强度 0~1
    // 显示内容
    var karaoke: Bool = true                 // 逐字卡拉OK；关=整句点亮
    var showNext: Bool = true                // 下一句预告
    var showTrans: Bool = true               // 译文
    var showRomaji: Bool = false             // 读音（罗马音/拼音）
    var convertScript: String = "none"       // none / simplified / traditional（简繁转换）
    // 动效
    var anim: String = "fade"                // none/fade/zoom/pop/slideUp/blurIn/rotateIn/bounce/wipe/typewriter
    var particles: String = "none"           // none/snow/petal/star/bubble/spark/note
    var particleDensity: Int = 50            // 0~100
    // 歌名报幕卡
    var titleMode: String = "change"         // off / change / always
    var titleSeconds: Double = 4.0
    // v1.3.0 演出模板 / 走马灯 / 渐隐 / 双行交替 / 全局隐藏
    var template: String = "classic"         // classic/vflow/marquee/bubble/tape/hero/dual/credits/minimal/karaoke
    var marquee: Bool = false                // 走马歌词
    var fadeEdges: Bool = false              // 渐隐透明
    var nextAlt: Bool = false                // 双行交替（当前句与下一句同大）
    var hidden: Bool = false                 // 全局隐藏
    var autoFit: Bool = true                 // v1.3.1 长句自动缩放（固定文字框，保持单行不换行）
    var exitAnim: String = "dissolve"        // v1.3.1 退场方式：none/fade/rise/sink/zoom/blur/dissolve/charFade/scatter
    // v0.3.2
    var particleSize: Double = 50            // 粒子大小 10~100（50 = 标准大小）

    init() {}

    enum CodingKeys: String, CodingKey {
        case theme, orientation, vertical, font, fontSize, fontWeight, letterSpacing, lineHeight, align
        case sung, unsung, transColor, textOpacity, strokeWidth, strokeColor, shadow
        case karaoke, showNext, showTrans, showRomaji, convertScript
        case anim, particles, particleDensity, titleMode, titleSeconds
        case template, marquee, fadeEdges, nextAlt, hidden, autoFit, exitAnim
        case particleSize
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = StyleConfig()
        func val<T: Decodable>(_ k: CodingKeys, _ def: T) -> T {
            (try? c.decodeIfPresent(T.self, forKey: k)) ?? def
        }
        theme = val(.theme, d.theme)
        orientation = val(.orientation, d.orientation)
        vertical = val(.vertical, d.vertical)
        font = val(.font, d.font)
        fontSize = val(.fontSize, d.fontSize)
        fontWeight = val(.fontWeight, d.fontWeight)
        letterSpacing = val(.letterSpacing, d.letterSpacing)
        lineHeight = val(.lineHeight, d.lineHeight)
        align = val(.align, d.align)
        sung = val(.sung, d.sung)
        unsung = val(.unsung, d.unsung)
        transColor = val(.transColor, d.transColor)
        textOpacity = val(.textOpacity, d.textOpacity)
        strokeWidth = val(.strokeWidth, d.strokeWidth)
        strokeColor = val(.strokeColor, d.strokeColor)
        shadow = val(.shadow, d.shadow)
        karaoke = val(.karaoke, d.karaoke)
        showNext = val(.showNext, d.showNext)
        showTrans = val(.showTrans, d.showTrans)
        showRomaji = val(.showRomaji, d.showRomaji)
        convertScript = val(.convertScript, d.convertScript)
        anim = val(.anim, d.anim)
        particles = val(.particles, d.particles)
        particleDensity = val(.particleDensity, d.particleDensity)
        titleMode = val(.titleMode, d.titleMode)
        titleSeconds = val(.titleSeconds, d.titleSeconds)
        template = val(.template, d.template)
        marquee = val(.marquee, d.marquee)
        fadeEdges = val(.fadeEdges, d.fadeEdges)
        nextAlt = val(.nextAlt, d.nextAlt)
        hidden = val(.hidden, d.hidden)
        autoFit = val(.autoFit, d.autoFit)
        exitAnim = val(.exitAnim, d.exitAnim)
        particleSize = val(.particleSize, d.particleSize)
    }
}

/// 持久化的全局偏好：样式 + 启用的平台
final class Prefs {
    static let shared = Prefs()

    private let defaults = UserDefaults.standard

    var style: StyleConfig {
        didSet { saveStyle() }
    }

    var enabledPlatforms: Set<String> {
        didSet { defaults.set(Array(enabledPlatforms), forKey: "enabledPlatforms") }
    }

    /// 是否跟随系统「正在播放」中的其它播放器（Apple Music / Spotify / 酷我 / 酷狗 / 洛雪等）
    var otherPlayers: Bool {
        didSet { defaults.set(otherPlayers, forKey: "otherPlayers") }
    }

    static let allPlatforms: [(id: String, name: String)] = [
        ("netease", "网易云音乐"),
        ("qq", "QQ 音乐"),
        ("soda", "汽水音乐")
    ]
    static let allPlatformIds: Set<String> = ["netease", "qq", "soda"]

    private init() {
        if let d = defaults.data(forKey: "styleConfig"),
           let s = try? JSONDecoder().decode(StyleConfig.self, from: d) {
            style = s
        } else {
            style = StyleConfig()
        }
        if let arr = defaults.array(forKey: "enabledPlatforms") as? [String] {
            enabledPlatforms = Set(arr)
        } else {
            enabledPlatforms = ["netease", "qq", "soda"]
        }
        if defaults.object(forKey: "otherPlayers") == nil {
            otherPlayers = true
        } else {
            otherPlayers = defaults.bool(forKey: "otherPlayers")
        }
    }

    private func saveStyle() {
        if let d = try? JSONEncoder().encode(style) {
            defaults.set(d, forKey: "styleConfig")
        }
    }

    /// 恢复默认样式（删除自定义 styleConfig）
    func resetStyle() {
        defaults.removeObject(forKey: "styleConfig")
        style = StyleConfig()
    }

    /// 用面板传来的 JSON 整体替换样式
    func replaceStyle(with data: Data) -> Bool {
        guard let s = try? JSONDecoder().decode(StyleConfig.self, from: data) else { return false }
        style = s
        return true
    }

    func styleDict() -> [String: Any] {
        if let d = try? JSONEncoder().encode(style),
           let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
            return obj
        }
        return [:]
    }
}


/// 本地导入字体管理：~/Library/Application Support/LyricBridge/fonts
final class FontStore {
    static let shared = FontStore()
    let dir: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let d = base.appendingPathComponent("LyricBridge/fonts", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()
    private let lock = NSLock()
    static let allowedExt: Set<String> = ["ttf", "otf", "ttc", "woff", "woff2"]

    private init() {}

    private func safe(_ name: String) -> String {
        let base = (name as NSString).lastPathComponent
        let bad = CharacterSet(charactersIn: "/\\:\0")
        return base.components(separatedBy: bad).joined(separator: "_")
    }

    func list() -> [String] {
        lock.lock(); defer { lock.unlock() }
        let files = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        return files.filter { f in
            !f.hasPrefix(".") && FontStore.allowedExt.contains((f as NSString).pathExtension.lowercased())
        }.sorted()
    }

    func data(for name: String) -> Data? {
        let f = safe(name)
        guard FontStore.allowedExt.contains((f as NSString).pathExtension.lowercased()) else { return nil }
        return try? Data(contentsOf: dir.appendingPathComponent(f))
    }

    /// 保存上传字体，返回存储后的文件名（族名 = 去掉扩展名的文件名）
    @discardableResult
    func add(name: String, data: Data) -> String? {
        guard data.count > 1024, data.count < 40 * 1024 * 1024 else { return nil }
        var f = safe(name)
        let ext = (f as NSString).pathExtension.lowercased()
        guard FontStore.allowedExt.contains(ext) else { return nil }
        let stem = (f as NSString).deletingPathExtension
        let cleanStem = stem.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanStem.isEmpty else { return nil }
        f = cleanStem + "." + ext
        let url = dir.appendingPathComponent(f)
        lock.lock()
        defer { lock.unlock() }
        do {
            try data.write(to: url, options: .atomic)
            return f
        } catch { return nil }
    }

    func remove(name: String) {
        let f = safe(name)
        lock.lock(); defer { lock.unlock() }
        try? FileManager.default.removeItem(at: dir.appendingPathComponent(f))
    }

    /// 生成给浏览器/WKWebView 用的 @font-face CSS（familyName = 文件名去扩展名）
    func css() -> String {
        var out = ""
        for f in list() {
            let stem = (f as NSString).deletingPathExtension
            let ext = (f as NSString).pathExtension.lowercased()
            let format: String
            switch ext {
            case "ttf": format = "truetype"
            case "otf": format = "opentype"
            case "woff2": format = "woff2"
            case "woff": format = "woff"
            case "ttc": format = "collection"
            default: format = "truetype"
            }
            let enc = f.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? f
            let fam = stem.replacingOccurrences(of: "\"", with: "").replacingOccurrences(of: "'", with: "")
            out += "@font-face{font-family:'\(fam)';src:url('/font?name=\(enc)') format('\(format)');font-display:swap;}\n"
        }
        return out
    }
}
