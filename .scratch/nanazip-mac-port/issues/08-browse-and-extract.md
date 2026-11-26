# 08: browse-and-extract

Type: task

Status: done

Blocked by: 06, 07

## Question

按 06 的引擎边界与 07 的布局，做出可用的归档窗口：打开归档、目录导航、排序、搜索、解压全部/选中项到指定目录（进度、取消、出错汇总）、校验、加密归档输密码、Quick Look 预览。验收：对 SeavenDays.7z 和样例归档各走一遍，解压结果用 `mac/test/verify-extract.py` 核对。

## Answer

**完成：归档窗口可用。** 代码在 `mac/app`（SwiftPM 包），`mac/build-app.sh` 产出 `build/mac/NanaZip.app`。

分层（自下而上）：
- `NanaZipKit`：`Archive`（包住引擎 C 接口，调用串行化）、`ArchiveTree`（从扁平路径建目录树，目录大小/文件数一次反向遍历汇总）。无界面依赖。
- `NanaZipUI`：`ArchiveSession`（一个窗口的全部状态：当前目录、选择、排序、搜索、前进后退栈、正在进行的操作、待回答的提问、结果报告）+ SwiftUI 视图。视图只读写 session，所以行为可以不经鼠标键盘直接测。
- AppKit 负责窗口、菜单、打开文件（`AppController`、`ArchiveWindowController`）——没用 SwiftUI 的 `DocumentGroup`，因为它假定文档可整体读入内存并可编辑。

验收证据（`mac/check.sh` 一条命令重跑，本次 78 项全过，日志 [evidence/08-check.log](../evidence/08-check.log)）：
- 打开 / 导航 / 排序 / 搜索 / 前进后退：对 SeavenDays.7z 逐项断言。
- 校验：15057 个文件无错；进度条在途中渲染成图。
- 解压选中项：选中的 3 项恰好落在目标目录顶层，报告的文件数等于选中项内的文件数。
- 覆盖询问：二次解压触发询问，答"全部跳过"后不再问。
- 取消：大归档取消后不留报告。
- 加密归档：提问 → 错密码报"Wrong password"并列出 4 个失败项 → 再次提问 → 对密码通过。
- Quick Look：临时目录里得到大小正确的真实文件，关闭预览后临时文件被清掉。
- **经窗口模型解出的整个归档再用 `verify-extract.py` 核对**：SeavenDays 15057 个文件、样例 5 个文件，CRC32 全部与归档头一致。
- 真实 .app 以自检模式启动并打开归档，窗口与菜单树导出核对。

界面截图：[主窗口](../evidence/08-ui/02-folder-selection.png) · [搜索](../evidence/08-ui/03-search.png) · [校验进度](../evidence/08-ui/04-testing.png) · [解压完成](../evidence/08-ui/06-extract-report.png) · [覆盖询问](../evidence/08-ui/07-overwrite-sheet.png) · [深色](../evidence/08-ui/08-dark.png) · [密码](../evidence/08-ui/09-password-sheet.png) · [错密码](../evidence/08-ui/10-wrong-password.png) · [失败列表](../evidence/08-ui/11-failures.png) · [真实应用窗口](../evidence/08-ui/app-real-window.png)

过程中发现并修掉的缺陷：
1. 取消被吞：引擎接口没检查 `SetCompleted` 的返回值，小归档上取消无效。
2. 文件数虚高：固实块必须从头解码，7-Zip 把"只是读过"的条目也计入 `NumFiles`（选 8789 个文件报 12074）。改为在回调里按 askMode 只数被请求的条目。
3. 表格重入警告：同一轮事件循环里两次换行数据会触发 `NSTableView` 的重入警告；双击进目录改为下一轮再换。`check.sh` 把日志里出现该警告视为失败。

**没有验证到的**（本会话驱动不了鼠标键盘：`screencapture` 不可用，System Events 的 AppleEvent 超时）：
- 选择解压目标目录的 `NSOpenPanel`、真正弹出的 Quick Look 面板、头加密归档打开时的 `NSAlert` 密码框、右键菜单、空格键预览——代码已写，路径下面的模型方法已测，但这几处的"最后一厘米"需要人点一遍。
- 用 `open -n` 经 LaunchServices 启动过一次，进程正常起来（之后已由我关闭）；看不到屏幕，无法确认它在前台的实际样子。
- 截图是非激活态离屏渲染：红绿灯为灰色、侧栏无毛玻璃，实际观感会更好而不是更差。
