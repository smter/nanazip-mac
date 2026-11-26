# Map: NanaZip macOS 移植

## Destination

NanaZip 完整移植到 macOS：一个界面美观的原生 Mac 应用（NanaZip.app），底下是同一套 NanaZip 引擎，命令行随应用一起提供。

- **里程碑 A（已达成，2026-11-26）**：在 macOS 上解开 ZSTD-7z 的 `~/Downloads/SeavenDays.7z`。
- **里程碑 B（2026-11-27 达成，待人工点验）**：一个能双击运行的 NanaZip.app——打开归档（打开面板 / 拖放 / 双击关联）、浏览目录、解压全部或选中项（带进度与取消）、校验、加密归档输密码、Quick Look 预览、新建归档；界面经截图核对，符合 macOS 观感。

## Notes

- 工具资源：`NanaZip/` 是上游 M2Team/NanaZip 克隆（submodule 固定在 93e5e4f7）；`~/Project/` 下的 7z/7z.so/7zz 是 7-Zip ZS 26.05 的 Linux aarch64 ELF，只能在 Docker 里当 oracle 用
- 已验证的失败路径（勿重试）：系统 p7zip 17.05（不支持容器内 ZSTD）、官方 7zz 26.06（仅支持独立 .zst）、py7zr 1.1.4 + 属性补丁（缺 ARM64 BCJ 过滤器，Python lzma 无 FILTER_ARM64）
- Docker（colima）可用，但 /tmp 不挂载，只能挂 /Users 下路径
- 备选路径：从 mcmilk/7-Zip-zstd 源码编译（无 mac 官方包）；优先用 NanaZip 自带代码
- 完成每个 ticket 后在 map.md 的 Decisions so far 追加一行（gist + 链接）
- **执行并入地图**（用户 2026-11-26/27 两次明确要求"持续自主推进、不要中断"）：本图的工单不止做决定，也把决定落成代码；HITL 类型的工单由 agent 自行取舍并在 Answer 里写明可推翻之处
- 原则性问题按 /poteto-mode；每个工单关闭前必须有实测证据（Prove It Works），证据放 `evidence/`
- 本机只有 Command Line Tools（Swift 6.0.3 / SDK 15.2），**没有 Xcode**；`screencapture -x` 报 `could not create image from display`（原因未查证，可能是屏幕录制权限或会话无显示器），界面核对先按应用内离屏渲染来做

## Decisions so far

- [01: inventory-mac-build](issues/01-inventory-mac-build.md): ~/Project 下的 7z 产物是下载的 7-Zip ZS 26.05 Linux aarch64 ELF，mac 上不可执行；Docker 内实测能完整校验 SeavenDays.7z（只缺 ZSTD 一个 coder），用作 oracle
- [02: nanazip-zstd-codec-analysis](issues/02-nanazip-zstd-codec-analysis.md): ZSTD(0x4F71101) 注册在 NanaZip.Core/Extensions/ZSCodecs，ARM64/BCJ/ARM 是 7-Zip 主线自带；源码 POSIX 分支完整，缺的是构建系统 + K7Base/Mile 胶水 + 6 处非 POSIX 代码，按 vcxproj 清单整体编译即可
- [03: minimal-zstd-7z-cli](issues/03-minimal-zstd-7z-cli.md): 不裁剪也不补 7z.so：按上游 vcxproj 清单用 clang 整体编出原生 `nanazip` + `NanaZip.Core.so`（补丁 82 行 + K7Base 垫片），3 个 ZSTD 样例往返逐字节一致
- [04: extract-seavendays](issues/04-extract-seavendays.md): 原生 `nanazip x` 3.7 秒解出 2.8G；15057 文件全量 CRC32 与归档头一致，`git fsck` 通过——里程碑 A 达成
- [05: gui-toolchain-and-verification](issues/05-gui-toolchain-and-verification.md): 无 Xcode 也行：SwiftPM 编 SwiftUI，脚本装配 .app；界面用进程内 `cacheDisplay` 离屏渲染成 PNG 取证
- [06: engine-boundary](issues/06-engine-boundary.md): 进程内 C 接口（`libNanaZipEngine.a` + 运行时加载 `NanaZip.Core.so`）：密码/覆盖/进度/取消都走回调；子进程方案速度不差但表达不了交互
- [07: app-shell-layout](issues/07-app-shell-layout.md): A 的骨架（侧栏目录树 + 表格 + 路径栏）加 B 的归档摘要头与主按钮；分栏浏览因丢失排序/大小信息不采用
- [08: browse-and-extract](issues/08-browse-and-extract.md): 归档窗口可用：浏览/排序/搜索/解压/校验/密码/预览全部经 `ArchiveSession` 断言，经窗口模型解出的 15057 个文件 CRC 全对；`mac/check.sh` 78 项通过。鼠标键盘层面的最后一厘米未能驱动，需人点一遍
- [09: app-bundle-and-integration](issues/09-app-bundle-and-integration.md): `build-app.sh` 产出带图标、文档类型、内置命令行、ad-hoc 签名的 NanaZip.app；40 个扩展名进“打开方式”且不改变任何已有默认应用
- [10: create-archive](issues/10-create-archive.md): 新建归档窗口可用：7z/ZIP/TAR × 各方法 × 级别 × 密码；原生造的 9 个归档与经界面模型造的加密归档都由参照实现解开且逐字节一致；ZIP 密码强制 AES
- [11: localization](issues/11-localization.md): 英文 + 简体中文两套界面，156 条译文沿用上游用词；键由编译器导出并与译文自动比对，缺译/多余/占位符不符即失败

## Not yet specified

- `NanaZip.Codecs`（额外哈希、.NET 单文件/asar/UFS 等归档格式）与 `NanaZip.ZS.Codecs`（Brotli/LZ4/LZ5/Lizard/FLZMA2）两个模块的移植——其中哈希部分依赖 Windows BCrypt，范围未知
- Finder 集成：右键菜单（Finder Sync 扩展 / Services）、Quick Look 插件——等应用主体成形后再看
- 分发：Developer ID 签名、公证、沙盒化、通用二进制（x86_64）——签名与公证需要用户的 Apple 开发者账号，属于人工步骤
- 更多语言：上游有 30 多种语言的 .resw，但键与 mac 界面不对应，无法机械转换——要么人工逐语言翻译这 156 条，要么等界面稳定后找社区
- 崩溃隔离：引擎现在与应用同进程，坏归档能带崩应用；是否把引擎挪进 XPC 服务（沙盒化时多半必须）
- 修改已有归档（添加/删除/重命名条目）、分卷、自解压、tar.gz/tar.zst 一步创建、压缩的高级参数（字典、线程、固实块）
- 设置项、关联更多格式、自动更新

## Out of scope

（暂无）
