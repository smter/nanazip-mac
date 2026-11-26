# 04: extract-seavendays

Type: task

Status: done

Blocked by: 03

## Question

用 03 的产物把 ~/Downloads/SeavenDays.7z 解压到 ~/Project/SeavenDays 并验收：无解压错误退出码、文件数与归档清单一致、抽样文件 CRC 校验通过（含 .git 目录可跑 git fsck 更佳）。完成后短期目标 A 达成，地图收口。

## Answer

**完成。短期目标 A 达成：SeavenDays.7z 已用原生 macOS 构建的 NanaZip 解到 `~/Project/SeavenDays`。**

做了什么：`build/mac/bin/nanazip x -o~/Project/SeavenDays ~/Downloads/SeavenDays.7z`，3.7 秒，退出码 0，输出 2.8G。

验收（脚本 `mac/test/verify-extract.py`，日志 [evidence/verify-extract-seavendays.log](../evidence/verify-extract-seavendays.log)）：
- 无解压错误：退出码 0。
- 文件数与归档清单一致：15057 文件 / 2324 目录全部存在，目标目录里没有归档之外的多余条目。
- CRC：不是抽样，而是**全量**——14898 个非空文件逐个重算 CRC32 与归档头里存的值比对，全部一致；其余 159 个是 0 字节文件（7z 不为空文件存 CRC），按大小核对。总字节数 2933180441，与 oracle（[01](01-inventory-mac-build.md)）报告一致。
- `git fsck --full`：退出码 0（仅有 dangling 对象提示，属正常），`git log` 可读。

一个需要解释的现象：`git status` 显示 45 个文件为已修改。原因不是解压错误——该仓库在 Windows 上打包（`core.filemode=false`），diff 为 2716 行增 / 2716 行删的纯换行符差异；用 `git -c core.autocrlf=true status` 复查为 0 个改动。即工作区字节与打包时一致，差异来自 Windows 侧的 autocrlf 设置没有随归档带过来。若要在 mac 上继续开发该仓库，在其中执行 `git config core.autocrlf true` 即可。
