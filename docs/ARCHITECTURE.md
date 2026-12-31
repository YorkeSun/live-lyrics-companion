# 架构与接口文档

## 1. 总览

直播歌词伴侣由三部分组成：

1. **原生 Swift 壳（`Sources/`）**：启动本地 HTTP 服务（`127.0.0.1:17860`）、轮询播放状态、匹配歌词、持久化样式、菜单栏与窗口；
2. **透明叠加层（`Resources/overlay_v6.html`）**：被 OBS / 直播姬 / 抖音直播伴侣的浏览器源加载，或作为控制台预览 iframe 加载；轮询 `/state` 渲染逐字卡拉 OK、粒子、模板与动效；
3. **控制台（`Resources/panel_v5.html`）**：WKWebView 里打开的本地网页，读写 `/api/*`，内嵌实时预览 iframe。

```
音乐 App（网易云 / QQ / 汽水 / 其他）
        │  播放状态（AppleScript / 本地接口 / MediaRemote Adapter）
        ▼
MediaRemoteMonitor + LyricService（AppDelegate 定时器每 0.5s 驱动）
        │  匹配歌词（网易云 / QQ / 汽水 / 其他）→ LyricDoc
        ▼
HTTPServer（127.0.0.1:17860）
        ├── /state  ──► overlay_v6.html（OBS 浏览器源 / 预览 iframe）
        └── /api/*  ◄─► panel_v5.html（控制台 WKWebView）
```

## 2. 数据流

- **播放状态**：`MediaRemoteMonitor` 每 0.5s 读取一次当前播放（曲名、歌手、平台、进度 elapsed、播放速率 rate、时间戳 timestamp、是否播放中）。
  - 三个原生平台优先走各自本地读取方式（网易云 / QQ 音乐 / 汽水）；
  - 其他播放器走系统「正在播放」：`mediaremote-adapter.pl` + `MediaRemoteAdapter.framework`（ad-hoc 签名的 App 进程内直连 MediaRemote 会被 macOS 拦截，所以适配器优先、直连兜底）。
- **歌词匹配**：`LyricService` 按「歌名 + 歌手」请求对应平台接口（QQ 带 `trans=1&roma=1`），`LyricParser` 解析逐字时间轴 / 翻译 / 罗马音；结果写入缓存 `~/Library/Application Support/LyricBridge/cache`。
- **偏移计算**：最终位置 `pos = elapsed + 播放经过时间×rate + 全局偏移 + 当前平台偏移`。所有平台默认偏移为 0。
- **样式下发**：控制台把完整 `StyleConfig`（JSON）POST 到 `/api/style`，`Prefs` 存入 UserDefaults 的 `styleConfig`；`/state` 把它和当前歌曲 / 歌词一起返回给叠加层与控制台。

## 3. 样式模型（StyleConfig 字段）

| 字段 | 默认 | 说明 |
| --- | --- | --- |
| theme | simple | 主题：simple/glass/neon/ink/gold/retro/cyber/paper/sunset/mono/candy/stage |
| orientation | landscape | landscape 横屏 16:9 / portrait 竖屏 9:16 |
| vertical | false | 竖排文字（从右往左） |
| font / fontSize / fontWeight / letterSpacing / lineHeight / align | PingFang SC / 58 / 700 / 0.02 / 1.25 / center | 字体排版 |
| sung / unsung / transColor | #ffe066 / rgba(255,255,255,.5) / rgba(255,255,255,.88) | 已唱色、未唱色、译文色（含透明度） |
| textOpacity / strokeWidth / strokeColor / shadow | 1 / 0 / #000000 / 1 | 不透明度、描边、投影 |
| karaoke / showNext / showTrans / showRomaji / convertScript | true / true / true / false / none | 显示内容与简繁转换 |
| anim | fade | 字体出现方式：none/fade/zoom/pop/slideUp/blurIn/rotateIn/bounce/wipe/typewriter |
| particles / particleDensity / particleSize | none / 50 / 50 | 粒子类型、密度（数量 0–100）、大小（10–100） |
| titleMode / titleSeconds | change / 4 | 歌名报幕卡 |
| template | classic | 演出模板：classic/vflow/marquee/bubble/tape/hero/dual/credits/minimal/karaoke |
| marquee / fadeEdges / nextAlt / hidden | false | 走马歌词 / 渐隐透明 / 双行交替 / 全局隐藏 |
| autoFit | true | 长句自动缩放（固定文字框，单行不换行） |
| exitAnim | dissolve | 退场方式：none/fade/rise/sink/zoom/blur/dissolve/charFade/scatter |

## 4. HTTP 路由

### GET

| 路径 | 返回 |
| --- | --- |
| `/` `/overlay` `/index.html` | 透明叠加层 HTML |
| `/panel` | 控制台 HTML |
| `/state` | `{status, statusText, track, lyric, style, enabledPlatforms, otherPlayers, leadGlobal, platformLeads, leadPlatformLead? ...}` |
| `/font.css` / `/font?name=` | 本地导入字体的 @font-face CSS / 字体文件 |
| `/api/fonts` | `{fonts:[文件名...]}` |
| `/appicon.png` | 1024 应用图标 PNG |
| `/debug` | 调试摘要（端口、当前曲目、歌词、偏移、读取通道） |
| `/debug/sim?platform=netease|qq|soda&title=&artist=&duration=` | 模拟播放（仅调试用） |

### POST（JSON）

| 路径 | 请求体 | 说明 |
| --- | --- | --- |
| `/api/style` | StyleConfig JSON | 覆盖保存样式 |
| `/api/style/reset` | `{}` | 恢复默认样式 |
| `/api/platforms` | `{enabled:[...], otherPlayers:bool}` | 启用平台开关 |
| `/api/lead` | `{global: 秒}` | 全局偏移 |
| `/api/lead/platform` | `{platform, value}` 或 `{platform, reset:true}` | 单平台偏移 / 归零 |
| `/api/rematch` | `{}` | 强制重新匹配歌词 |
| `/api/font/import` | `{name, data(base64)}` | 导入本地字体（上限约 48MB） |
| `/api/font/remove` | `{name}` | 删除导入字体 |

## 5. 叠加层（overlay_v6.html）关键机制

- `normStyle()` 把 `/state` 里的 style 补齐默认值；
- `composeBodyClass()` 把主题、方向、模板、对齐、走马灯、渐隐、双行交替、隐藏、自动缩放等拼成 body class，全部样式由 CSS 变量驱动（`--fs --sung --unsung --trc --font ...`）；
- `buildLine(idx)` 按逐字时间轴切分 `.w` span，逐帧设置 `--p`（0→1）驱动卡拉 OK 渐变；
- `fitStage()` / `fitLine()`：自动缩放，先清空 inline fontSize，累加 `.w` 的 offsetWidth（竖排用 offsetHeight），超出可用宽度时按比例缩小字号；
- `spawnGhost()`：换句时克隆旧 `#stage` 为 `.ghost.ex-<exitAnim>`，按原位置 fixed 定位，执行对应退场动画后 2200ms 移除；
- 粒子：`#fx` canvas 2D，`makeParticle()` 按类型生成，`r` 统一乘 `fxScale() = 0.25 + particleSize/100*1.5`；
- 轮询 `/state`：每 450ms 一次，样式变化才重建（`styleKey` 比较）。

## 6. 持久化位置

- UserDefaults：`styleConfig`、`enabledPlatforms`、`otherPlayers`、`leadSec`、`platformLeadSec`、`port` 等；
- `~/Library/Application Support/LyricBridge/fonts/`：导入字体；
- `~/Library/Application Support/LyricBridge/cache/`：歌词缓存；
- 日志：`/tmp/lyricbridge.log`。

## 7. 构建

`./build.sh`：`swiftc -O -wmo` 编译 14 个 Swift 源文件，链接 AppKit / Foundation / Network / WebKit；拷贝 `overlay_v6.html → overlay.html`、`panel_v5.html → panel.html`、Info.plist、AppIcon、MediaRemote 适配器；ad-hoc codesign。
