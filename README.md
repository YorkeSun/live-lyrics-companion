# 直播歌词伴侣（LyricBridge）

> macOS 原生实时歌词叠加工具：抓取网易云音乐、QQ 音乐、汽水音乐（以及系统「正在播放」支持的其他播放器）的歌词，以透明背景逐字卡拉 OK 叠层输出到 OBS / 哔哩哔哩直播姬 / 抖音直播伴侣的浏览器源。

[![Platform](https://img.shields.io/badge/platform-macOS%2013%2B-blue)](https://www.apple.com/macos/)
[![Language](https://img.shields.io/badge/language-Swift-orange)](https://swift.org/)
[![Version](https://img.shields.io/badge/version-0.3.3-green)](docs/RELEASE-v0.3.3.md)
[![License](https://img.shields.io/badge/license-MIT-brightgreen)](LICENSE)
[![For](https://img.shields.io/badge/for-%E5%BC%B9%E7%90%B4%E7%9A%84%E4%BA%91%E9%9B%80-ffd76a)](#鸣谢)

<p align="center">
  <img src="docs/screenshots/icon.png" width="140" alt="直播歌词伴侣 App 图标">
</p>

<p align="center">
  <img src="docs/screenshots/panel-main.png" width="860" alt="控制台界面">
</p>

---

## 目录

- [为什么做这个](#为什么做这个)
- [功能特性](#功能特性)
- [界面与效果截图](#界面与效果截图)
- [下载安装](#下载安装)
- [快速上手](#快速上手)
- [控制台七个标签页](#控制台七个标签页)
- [支持的平台与歌词来源](#支持的平台与歌词来源)
- [演出模板 / 主题 / 动效](#演出模板--主题--动效)
- [快捷键与菜单栏](#快捷键与菜单栏)
- [从源码构建](#从源码构建)
- [项目结构](#项目结构)
- [HTTP 接口](#http-接口)
- [隐私说明](#隐私说明)
- [免责声明](#免责声明)
- [鸣谢与灵感来源](#鸣谢与灵感来源)
- [许可证](#许可证)

---

## 为什么做这个

Windows 上有「歌幕 LAYRIC」这类成熟的直播歌词软件，但 macOS 上一直缺一个「能在 OBS 里优雅叠出逐字卡拉 OK 歌词、还能深度自定义」的工具。直播歌词伴侣用原生 Swift + 本地网页叠加层实现了这条链路：

- **不登录、不抓聊天记录、不连外网服务**：只读取本机三个音乐客户端正在播放的歌曲与公开歌词接口；
- **不依赖虚拟摄像头、无需色键**：叠加层本身就是透明底，OBS / 直播姬 / 抖音直播伴侣的「浏览器源」直接粘贴一条地址即可；
- **可深度自定义**：12 套主题、10 种演出模板、10 种字体出现方式、8 种粒子、9 种退场方式、长句自动缩放，颜色字体字号全部自由调。

## 功能特性

### 抓取与同步

- 支持 **网易云音乐、QQ 音乐、汽水音乐** 三个原生平台，逐字歌词 / 翻译 / 罗马音自动匹配；
- **其他播放器**：通过 macOS 系统「正在播放」读取 Apple Music、Spotify、酷我、洛雪等播放器信息，再从已勾选的歌词源按顺序检索歌词；
- **逐平台歌词偏移**：全局偏移 + 网易云 / QQ / 汽水 / 其他播放器各自独立偏移，默认全部为 0，按听感自行调节（正值提前、负值延后）；
- **重新匹配**：换歌、歌词缺失或译文为空时一键重新拉取歌词；
- 播放器暂停 / 继续 / 切歌自动跟随。

### 画面与排版

- 横屏 16:9 / 竖屏 9:16 画布自适应；支持古风竖排（从右往左）；
- **长句自动缩放（默认开启）**：文字框固定，超长句自动按比例缩小字号保持单行不换行，主歌词与译文同步缩放；
- 逐字卡拉 OK 渐变 / 整句点亮切换；下一句预告、译文、读音显示开关；简繁转换；
- **双行交替**（当前句与下一句同大）、**走马歌词**（底部滚动预告）、**渐隐透明**（预告/译文/走马灯左右渐隐）；
- 歌名报幕卡：关闭 / 换歌时显示 / 一直显示，停留时长可调。

### 主题 / 模板 / 动效（全部可自定义）

- **12 套主题**：简约、玻璃、霓虹、水墨、黑金、复古、赛博、信笺、落日、留白、糖果、舞台；
- **10 种演出模板**：经典字幕、竖排句流、跑马灯牌、对话气泡、纸带逐字、大字居中、双行交替、电影片尾、极简顶部、卡拉OK双行；
  - 模板只是「布局 + 字体 + 字号 + 配色 + 字体出现方式」的一键预设，**套用后可继续自由修改任何一项**，不会被锁死；再次点击模板可恢复该模板默认；
- **10 种字体出现方式**：无、淡入、放大收缩、弹性弹出、上滑、焦点模糊、旋转进入、回弹、擦除显现、打字机；
- **8 种粒子特效**：飘雪、花瓣、星光、气泡、火花、音符、灵蝶光景；支持调整 **粒子密度（数量）** 与 **粒子大小**；
- **9 种退场方式**：直接切换、整行淡出、上浮淡出、下沉淡出、缩小消失、模糊消散、逐字消散（默认）、逐字渐隐、逐字飘散；
- **颜色完全自定义**：已唱色、未唱色 + 透明度、译文色 + 透明度、描边粗细/颜色、投影强度、文字整体不透明度；
- **本地字体导入**：支持 ttf / otf / ttc / woff / woff2，导入后 OBS 叠加层与预览同步生效。

### 输出与直播软件适配

- 一条浏览器源地址，**OBS、哔哩哔哩直播姬、抖音直播伴侣等通用**，透明底、无需色键；
- 控制台内嵌 **实时预览**（16:9 / 9:16，随样式实时更新）；
- 全局隐藏 / 显示歌词（连同报幕卡与粒子一起隐藏）；
- 原生 macOS 应用：显示在程序坞、顶部菜单栏与 ⌘Tab 切换器，带菜单栏歌词滚动与快捷键。

## 界面与效果截图

| 控制台（实时预览 / 主题与模板） | 控制台 · 动效粒子与退场 |
| --- | --- |
| ![控制台](docs/screenshots/panel-main.png) | ![动效粒子](docs/screenshots/panel-fx.png) |

| 双行交替 | 电影片尾 | 极简顶部 |
| --- | --- | --- |
| ![双行交替](docs/screenshots/tpl-dual.png) | ![电影片尾](docs/screenshots/tpl-credits.png) | ![极简顶部](docs/screenshots/tpl-minimal.png) |

| 长句自动缩放 | 纸带模板 + 自定义配色 | 关于页面 |
| --- | --- | --- |
| ![自动缩放](docs/screenshots/autofit.png) | ![纸带自定义配色](docs/screenshots/tape-custom-color.png) | ![关于](docs/screenshots/panel-about.png) |

| 粒子大小 20 | 粒子大小 100 |
| --- | --- |
| ![小粒子](docs/screenshots/particle-small.png) | ![大粒子](docs/screenshots/particle-large.png) |

## 下载安装

1. 前往本仓库的 **Releases** 页面下载最新版 `直播歌词伴侣-0.3.3.zip`（或更高版本）；
2. 解压后把 `直播歌词伴侣.app` 拖入「应用程序」文件夹；
3. 首次打开若提示「无法验证开发者」，到「系统设置 → 隐私与安全性」点击「仍要打开」。

> 系统要求：macOS 13.0 及以上（Apple Silicon / Intel 均可）。应用为本地 ad-hoc 签名，未经过 Apple 公证。

## 快速上手

1. 打开「直播歌词伴侣」，控制台窗口会自动出现；
2. 在「支持平台」中勾选你使用的音乐软件（默认全选网易云音乐、QQ 音乐、汽水音乐 + 其他播放器）；
3. 用任意一个音乐 App 播放歌曲，左侧实时预览与状态栏会显示匹配到的歌词；
4. 复制左侧「浏览器源地址」：`http://127.0.0.1:17860/overlay`；
5. 打开 OBS / 哔哩哔哩直播姬 / 抖音直播伴侣 → 添加「浏览器 / 网页」来源 → 粘贴地址；
   - 横屏画布建议 1920×1080（条幅字幕可设 1920×400），竖屏画布设 1080×1920；
   - 叠加层是透明背景，**不需要抠像 / 色键**；
6. 在控制台右侧七个标签页里调整外观，改动实时生效，OBS 里同步变化。

## 控制台七个标签页

| 标签页 | 内容 |
| --- | --- |
| ① 同步与偏移 | 全局偏移 + 网易云 / QQ 音乐 / 汽水音乐 / 其他播放器独立偏移（默认全部 0），当前播放信息，重新匹配 |
| ② 主题与模板 | 12 套主题（配色与质感起始预设）、10 种演出模板（可继续修改的一键预设） |
| ③ 字体排版 | 字体选择、导入本地字体、字重、字号、字距、行高、对齐、横竖屏、竖排文字、长句自动缩放 |
| ④ 颜色质感 | 已唱色、未唱色 + 透明度、译文色 + 透明度、文字不透明度、描边粗细/颜色、投影强度（全部自由自定义） |
| ⑤ 动效粒子 | 字体出现方式、粒子类型 / 密度 / 大小、走马歌词、渐隐透明、9 种退场方式 |
| ⑥ 内容报幕 | 歌名报幕卡开关与时长、卡拉OK、下一句、译文、读音、双行交替、简繁转换、恢复默认样式 |
| ⑦ 关于 | 图标、版本号、制作人、致谢与献词 |

## 支持的平台与歌词来源

| 平台 | 方式 | 说明 |
| --- | --- | --- |
| 网易云音乐 | 网易云公开歌词接口（读取本机播放状态 + 逐字歌词） | 需要登录网易云客户端并播放 |
| QQ 音乐 | QQ 音乐公开歌词接口（含翻译 / 罗马音） | 需要登录 QQ 音乐客户端并播放 |
| 汽水音乐 | 汽水音乐歌词接口（歌词 + 翻译） | 汽水封面接口不稳定，封面暂不处理 |
| 其他播放器 | macOS 系统「正在播放」（MediaRemote） | 支持 Apple Music、Spotify、酷我、洛雪等任何接入系统 Now Playing 的播放器；歌词从已勾选的歌词源按顺序检索 |

> 三个原生平台走各自实时接口；其他播放器先读系统「正在播放」，再按顺序去已勾选的歌词源里找歌词。

## 演出模板 / 主题 / 动效

- **主题（12）**：简约、玻璃、霓虹、水墨、黑金、复古、赛博、信笺、落日、留白、糖果、舞台
- **模板（10）**：经典字幕、竖排句流、跑马灯牌、对话气泡、纸带逐字、大字居中、双行交替、电影片尾、极简顶部、卡拉OK双行
- **字体出现方式（10）**：无、淡入、放大收缩、弹性弹出、上滑、焦点模糊、旋转进入、回弹、擦除显现、打字机
- **粒子（8）**：飘雪、花瓣、星光、气泡、火花、音符、灵蝶光景
- **退场方式（9）**：直接切换、整行淡出、上浮淡出、下沉淡出、缩小消失、模糊消散、逐字消散、逐字渐隐、逐字飘散

## 快捷键与菜单栏

| 菜单项 | 快捷键 |
| --- | --- |
| 打开控制台 | ⌘, |
| 重新匹配歌词 | ⌘R |
| 隐藏 / 显示歌词 | ⌘⇧H |
| 复制浏览器源地址 | ⌘C |
| 在浏览器中预览歌词 | ⌘O |
| 歌词提前 0.3 秒 / 延后 0.3 秒 | ⌘] / ⌘[ |
| 全局偏移归零 | ⌘0 |

菜单栏 ♪ 状态项会滚动显示当前歌词行；「歌词」菜单里还有当前平台偏移的快捷调整与还原。

## 从源码构建

只需要 macOS 自带的 Swift 工具链（Xcode Command Line Tools），无第三方依赖：

```bash
git clone https://github.com/YorkeSun/LyricBridge.git
cd LyricBridge
./build.sh
open "build/直播歌词伴侣.app"
```

`build.sh` 做的事情：调用 `swiftc` 编译 `Sources/` 下全部 Swift 源码并链接 AppKit / Foundation / Network / WebKit → 拷贝 `Resources/` 里的叠加层、控制台、Info.plist、图标、MediaRemote 适配器 → `codesign` ad-hoc 签名 → 输出 `build/直播歌词伴侣.app`。

## 项目结构

```
LyricBridge/
├── Sources/                         # Swift 原生部分
│   ├── main.swift                   # 入口
│   ├── AppDelegate.swift            # 生命周期、HTTP 路由、菜单栏、关于窗口
│   ├── ControlWindow.swift          # WKWebView 控制台窗口
│   ├── HTTPServer.swift / HTTP.swift# 本地 HTTP 服务（127.0.0.1:17860）
│   ├── StyleSettings.swift          # StyleConfig 样式模型与持久化（含字体管理）
│   ├── Models.swift                 # NowPlaying / 歌词模型
│   ├── MediaRemoteMonitor.swift     # 系统「正在播放」读取（Adapter 优先，直连兜底）
│   ├── LyricService.swift           # 轮询调度、歌词匹配、偏移、状态聚合
│   ├── LyricParser.swift            # LRC / 逐字 / 翻译 解析
│   ├── QRC.swift                    # QQ 音乐 QRC 加密歌词解密
│   └── Providers/                   # NetEaseProvider / QQProvider / SodaProvider
├── Resources/
│   ├── overlay_v6.html              # OBS / 直播姬 叠加层（当前版本）
│   ├── panel_v5.html                # 控制台网页（当前版本）
│   ├── Info.plist                   # 应用元信息（v0.3.3）
│   ├── AppIcon.icns / AppIcon-1024.png
│   ├── mediaremote-adapter.pl       # 第三方 Now Playing 适配器脚本（BSD-3-Clause）
│   └── MediaRemoteAdapter.framework # 第三方适配器二进制（BSD-3-Clause）
├── docs/
│   ├── ARCHITECTURE.md              # 架构与接口文档
│   ├── RELEASE-v0.3.3.md            # 当前版本更新说明
│   └── screenshots/                 # 文档截图
├── build.sh                         # 一键构建脚本
├── LICENSE                          # MIT
├── THIRD_PARTY_NOTICES.md           # 第三方组件声明
├── CHANGELOG.md
└── .gitignore
```

## HTTP 接口

本地服务只监听 `127.0.0.1:17860`，不对外网开放。常用接口（完整列表见 [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)）：

| 方法 | 路径 | 说明 |
| --- | --- | --- |
| GET | `/overlay` | 透明背景歌词叠加层（OBS / 直播姬 / 抖音直播伴侣 浏览器源） |
| GET | `/panel` | 控制台网页 |
| GET | `/state` | 当前歌曲、歌词、样式、偏移等完整状态 JSON |
| POST | `/api/style` | 更新样式（StyleConfig JSON） |
| POST | `/api/style/reset` | 恢复默认样式 |
| POST | `/api/platforms` | 勾选启用平台 / 其他播放器 |
| POST | `/api/lead` / `/api/lead/platform` | 设置全局偏移 / 单平台偏移 |
| POST | `/api/rematch` | 重新匹配歌词 |
| POST | `/api/font/import` / `/api/font/remove` | 导入 / 移除本地字体 |

## 隐私说明

- 所有数据都只在本机处理：本地 HTTP 服务只绑定 `127.0.0.1`，不监听局域网、不上传任何信息；
- 不上传歌曲、账号、登录信息；不读取音乐 App 的账号凭据；
- 歌词与播放信息仅用于实时显示，配置保存在 `~/Library/Application Support/LyricBridge/`。

## 免责声明

- 本项目仅用于个人学习、研究与直播展示，与网易云音乐、QQ 音乐、汽水音乐、抖音、哔哩哔哩、OBS 等公司/产品没有任何关联；
- 歌词内容版权归各音乐平台及权利人所有，请勿用于商业侵权用途；
- 第三方接口可能随平台更新而变化，若出现无法匹配歌词请更新或在 Issues 反馈。

## 鸣谢与灵感来源

- 感谢 **Lyrimuse** 的界面与设置分组思路、**歌幕 LAYRIC** 的主题 / 字体 / 配色自定义思路、**词秀** 的走马歌词与渐隐透明、**Elitesand Pro 聲嶼** 的演出模板、**Nexus PlayerCap** 的直播姬适配流程、**163MusicLyrics** 的逐字歌词实现参考；
- 系统「正在播放」读取使用 [ungive/mediaremote-adapter](https://github.com/ungive/mediaremote-adapter)（BSD-3-Clause）；
- 制作人：**Yorke Sun**（[https://github.com/YorkeSun](https://github.com/YorkeSun)）
- 使用 **豆包工作**；**DeepSeek 4.1 Flash** 制作 —— 鸣谢二者，做到现在都没花钱；
- **为「弹琴的云雀」开发。**

## 许可证

本项目基于 [MIT License](LICENSE) 开源。

随包的 `Resources/mediaremote-adapter.pl` 与 `Resources/MediaRemoteAdapter.framework` 为第三方组件，遵循 BSD-3-Clause License，版权归 Jonas van den Berg 及贡献者所有，详见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。
