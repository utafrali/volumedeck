# VolumeDeck

[English](README.md) · [Türkçe](README.tr.md) · 简体中文 · [Español](README.es.md) · [हिन्दी](README.hi.md) · [العربية](README.ar.md) · [Français](README.fr.md)

一款小巧的 macOS 菜单栏应用：列出当前正在发声的应用，并可分别调低每个应用的音量或将其静音。

## 系统要求

- macOS 14.2 或更高版本
- Xcode 命令行工具（Swift 工具链）

## 构建与安装

```sh
./build.sh            # 构建并签名 build/VolumeDeck.app
./build.sh --install  # 同时安装到 ~/Applications 并打开
```

签名身份默认使用钥匙串中的第一个 “Apple Development” 身份，也可以通过 `VOLUMEDECK_SIGN_ID` 指定。如果找不到任何身份，则使用 ad-hoc 签名，此时每次构建后权限都可能被重置。

如需使用其他 bundle ID，请设置 `VOLUMEDECK_BUNDLE_ID`（默认为 `app.volumedeck.VolumeDeck`）。

## 权限

首次使用时，macOS 会请求“系统录音”权限。没有该权限就无法调整应用音量。如果调整过的应用没有声音，请在“系统设置”>“隐私与安全性”>“录屏与系统录音”中允许 VolumeDeck。

## 使用方法

- **正在播放**：当前正在发声的应用。**最近**：最近 10 分钟内停止发声的应用。**已调整**：其他更改过设置的应用。
- 滑块用于调低音量，扬声器按钮用于静音，“全部静音”会让所有声音静音。
- 菜单栏图标以十级显示系统音量。有应用正在播放时扬声器为实心，系统静音时带斜线。
- 音量键：应用音量会随系统音量升高，并随之回落；静音键与“全部静音”是同一个状态。系统音量已达最大时，继续按音量增大键会逐步恢复被调低和被静音的应用。
- ⋯ 菜单中包含语言（English、Türkçe、简体中文、Español、हिन्दी、العربية、Français 或系统语言）、“登录时启动”和退出。
- 退出应用后设置仍会保留。

## 限制

- 按应用控制声音，而不是按浏览器标签页。
- 只有 VolumeDeck 运行时，单个应用的音量设置才生效；退出后声音恢复正常。
- 音量只能调低，不能超过 100%。
- 调整过的应用会在默认输出设备上播放，比平时晚约 22 毫秒。

## 工作原理

VolumeDeck 通过 Core Audio 监视正在输出声音的进程。对于每个调整过的应用，它会创建一个 Core Audio 进程 tap，将原始输出静音，应用所选增益，再在默认输出设备上播放结果。音量为 100% 的应用不受影响。不会录制或存储任何音频。

## 开发

```sh
swift test                                      # 测试
swift run VolumeDeck --dump                     # 列出音频进程（无界面）
open -n build/VolumeDeck.app --args --popover   # 打开真实的菜单栏窗口
```

## 许可证

[MIT](LICENSE)
