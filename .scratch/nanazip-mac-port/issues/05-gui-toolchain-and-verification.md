# 05: gui-toolchain-and-verification

Type: task

Status: done

Blocked by: None (can start immediately)

## Question

没有 Xcode、`screencapture` 不可用（原因未查证）的前提下，能否构建一个 SwiftUI/AppKit 的 .app 并核对它的界面？产出：一条能从命令行构建 .app 的路径，以及一个把窗口内容离屏渲染成 PNG 的手段（后续所有界面工单都靠它取证）。若不可行，记录需要用户做的人工步骤（装 Xcode / 授权）。

## Answer

**可行，不需要 Xcode，也不需要屏幕录制权限。**

- **构建**：Command Line Tools 自带的 SwiftPM（Swift 6.0.3，SDK 15.2）能直接编译 SwiftUI + AppKit 可执行文件（探针：`NavigationSplitView` + `Table`，`swift build -c release` 首次 35 秒）。`.app` 只是一个目录结构（`Contents/MacOS`、`Info.plist`、`Resources`），用脚本装配即可；`actool`、`iconutil`、`sips`、`codesign` 都在。
- **界面取证**：进程内把窗口的 frame view 用 `bitmapImageRepForCachingDisplay` + `cacheDisplay(in:to:)` 画进位图再写 PNG。探针输出 1600×1104（2x），标题栏、红绿灯、侧栏、表格都在图里：[evidence/05-offscreen-render-probe.png](../evidence/05-offscreen-render-probe.png)。应用需以 `.accessory` 激活策略把窗口 `orderFrontRegardless` 后再画。
- **限制**：这样画出来的是非激活态窗口（红绿灯是灰的、侧栏没有毛玻璃透出的桌面）；`screencapture` 在本会话不可用，原因没有查证。真正的鼠标键盘交互无法从这里驱动，所以交互逻辑要放在可以不经界面直接调用的模型层里测。
- 没有 Xcode 的后果：不能用 Asset Catalog 的编译型图标流程以外的 Xcode 专属功能（Interface Builder、XCUITest、SwiftUI 预览）；`xcodebuild` 不可用，所以工程形态是 SwiftPM 包 + 装配脚本，而不是 .xcodeproj。
