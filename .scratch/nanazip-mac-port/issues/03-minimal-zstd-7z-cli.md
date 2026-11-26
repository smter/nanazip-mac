# 03: minimal-zstd-7z-cli

Type: prototype

Status: done

Blocked by: 01, 02

## Question

基于 01/02 的结论，在 macOS 上编译产出一个能解 ZSTD-7z（含 BCJ 过滤链）的最小命令行工具。原型形态优先：复用现有 7z.so/7z 框架补 codec，还是裁剪 NanaZip 解码核心单独链接。验收：能列出并试解一个小型 ZSTD-7z 样例。

## Answer

**结论：两个候选形态都不选。直接把 NanaZip 的命令行前端 + NanaZip.Core 整体用 clang 编出来，得到原生 arm64 的 `nanazip` + `NanaZip.Core.so`。**

为什么不是题面的两个选项：
- "复用现有 7z.so 补 codec"——[01](01-inventory-mac-build.md) 查明那是 Linux ELF，mac 上不可加载。
- "裁剪 NanaZip 解码核心单独链接"——[02](02-nanazip-zstd-codec-analysis.md) 查明源码的 POSIX 分支完整，整体编译比裁剪更省事，而且产物就是整体移植要的那个 CLI，不是一次性原型。

产物（代码在 `mac/`，说明见 [mac/README.md](../../../mac/README.md)）：
- `mac/Makefile`：源清单直接从上游 `NanaZip.Universal.Console.vcxproj` / `NanaZip.Core.vcxproj` 读出（79 + 276 个编译单元，另加 36 个 zstd/LZ4/xxHash 的 C 文件）。
- `mac/patches/0001`：从 7-Zip 26.06 恢复 3 个 POSIX 文件；`0002`：修 6 处 NanaZip 改动中的 Windows 假设（两棵源码树共 82 行增 / 10 行删）。
- `mac/shim/K7Base.{h,cpp}`：策略层垫片，一律返回 Windows 上"未配置策略"时的默认值。
- `mac/prepare-src.sh`：把 submodule 固定提交 + 补丁检出到 `build/src`，可重复执行。

验收（实测）：
- 从干净状态 `prepare-src.sh && make -j10`：0 error / 0 warning，约 8.4 秒。
- `nanazip i` 的 codec 表含 `4F71101 ZSTD`、`A ARM64`、`3030103 BCJ`、`3030501 ARM`；识别 60+ 种归档格式。
- 小样例：用 Linux 7-Zip ZS（oracle）在 Docker 里造 3 个 ZSTD-7z（`ARM64+ZSTD` 固实、纯 ZSTD 非固实、`BCJ+ARM+ZSTD` 链），原生 `nanazip t` + `x` 后与原目录 `diff -r` 全同。日志 [evidence/sample-roundtrip.log](../evidence/sample-roundtrip.log)，脚本 `mac/test/{make-samples,sample-roundtrip}.sh`。
- 顺带对目标归档跑了 `nanazip t`：`Everything is Ok`，2324 目录 / 15057 文件 / 2933180441 字节，3.5 秒，与 oracle 数字一致（[evidence/native-test-seavendays.log](../evidence/native-test-seavendays.log)）。
- 负对照：把归档第 900000000 字节改掉后 `nanazip t` 报 `CRC Failed` / `Data Error` 并以退出码 2 结束——说明"Ok"不是空转。

已知缺口（入雾，不挡 A）：`NanaZip.Codecs`（额外哈希与归档格式）和 `NanaZip.ZS.Codecs`（Brotli/LZ4/LZ5/Lizard/FLZMA2 coder）未移植；zstd/LZ4/xxHash 暂时静态并进 Core.so。

关于类型：本工单标的是 prototype（HITL），但用户本会话明确要求不中断地自主推进，所以没有等人工反馈；形态选择若有异议可以推翻，`mac/` 与上游源码完全隔离。
