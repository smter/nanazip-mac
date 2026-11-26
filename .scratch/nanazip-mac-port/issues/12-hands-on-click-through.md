# 12: hands-on-click-through

Type: task

Status: ready-for-human

Blocked by: None (can start immediately)

## Question

本地图里所有界面工单都是在"看不到屏幕、动不了鼠标"的条件下完成的（`screencapture` 不可用，System Events 的 AppleEvent 超时）。模型层和离屏渲染都测过，但下面这些只有人坐在屏幕前才能确认。请照单点一遍，把结果（通过 / 现象）记在本文件的 Comments 里；发现的问题各开一个工单。

准备：`mac/build-app.sh` 后双击 `build/mac/NanaZip.app`（或 `open build/mac/NanaZip.app`）。

- [ ] 首次启动没有被 Gatekeeper 拦下（ad-hoc 签名、本机构建，预期不拦；若拦了记下提示原文）
- [ ] 欢迎窗口：图标、两个按钮、最近列表显示正常；窗口可拖动；激活态下的观感（红绿灯彩色、侧栏毛玻璃）是否顺眼
- [ ] 把 `~/Downloads/SeavenDays.7z` 拖进欢迎窗口 → 打开归档窗口
- [ ] 侧栏点目录、表格双击目录、工具栏后退/前进、⌘↑、底部路径栏点击，都能导航
- [ ] 点表头排序；搜索框输入 `gradle` 出结果，清空后恢复
- [ ] 选一个文本或图片文件按空格 → 弹出快速查看；关闭后再选别的再按
- [ ] 右键菜单：打开 / 快速查看 / 解压缩… / 拷贝名称
- [ ] "全部解压缩…" → 目录选择面板 → 进度条走动、可点 ✕ 取消 → 完成后"在访达中显示"能定位
- [ ] 对同一目录再解一次 → 弹覆盖询问；试"保留两者""跳过 + 应用到全部"
- [ ] 打开 `build/sample/enc/header-encrypted.7z`（密码 `secret`）→ 弹密码框；先输错一次看提示，再输对
- [ ] 打开 `build/sample/enc/data-encrypted.7z` → 能直接列出；点"测试压缩包"才要密码
- [ ] 文件 > 新建压缩包…：拖入几个文件/文件夹，选 7z + Zstandard + 密码 + 加密文件名 → 创建… → 保存面板 → 进度 → 完成；再用应用打开它
- [ ] 把一个文件夹拖到 Dock 图标 → 出现新建压缩包窗口；把一个 .7z 拖到 Dock 图标 → 打开它
- [ ] 访达里右键一个 .7z →"打开方式"里有 NanaZip
- [ ] 窗口缩到最小尺寸（640×400）时布局不破；全屏正常
- [ ] 浅色 / 深色外观切换时界面跟随
- [ ] 关于 NanaZip 面板显示版本号与 Credits

## Answer

（待认领）
