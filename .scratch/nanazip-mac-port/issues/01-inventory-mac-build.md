# 01: inventory-mac-build

Type: research

Status: done

Blocked by: None (can start immediately)

## Question

~/Project/ 下 11月3日自编译的 7z/7z.so/7zz 是从哪个源码构建的（本仓库？p7zip？7-Zip-zstd？），是否已支持 7z 容器内 ZSTD codec 的解码？若已支持，直接用它解 SeavenDays.7z 即可终结本图；若不支持，给 03 提供它缺什么（ZSTD codec 注册？ARM64 BCJ？）的结论。

## Answer

**结论：那批产物不是 mac 构建，也不是本机自编译；它们支持容器内 ZSTD，但只能在 Linux 上跑。**

- 来源：`~/Project/{7z,7z.so,7za,7zr,7zz}` 是 `~/Project/7zz-linux.zip`（2026-11-26 21:24 下载）解出的五个文件，zip 内时间戳 2026-11-02 20:0x 与落盘 mtime（+8h 时区）吻合。`file` 报告全部为 **ELF 64-bit aarch64 / GNU/Linux**，macOS 上 `cannot execute binary file`。
- 版本串：`7-Zip (z) 26.05 ZS v1.5.7 R1 (arm64) … 2016- Tino Reichardt, 2022- Sergey G. Brester, 2026- fzxx : 2026-11-02` —— 即 mcmilk/7-Zip-zstd 系（fzxx 分支）的 Linux 构建，不是 p7zip，也不是本仓库 NanaZip。
- 能力（在 colima 的 `debian:stable-slim` 容器里实测 `7zz i`）：codec 表含 `4F71101 ZSTD`、`A ARM64`、`3030103 BCJ`、`3030501 ARM`，覆盖 SeavenDays.7z 所需的全部四个 coder。
- 对验收归档的实测：容器内 `7zz l` 正确识别 `Method = ARM64 BCJ ARM ZSTD`（官方 7zz 26.06 显示为 `ARM64 BCJ ARM 04F71101`，即只缺 ZSTD 这一个 coder）；`7zz t` 全量通过：`Everything is Ok`，Folders 2324 / Files 15057 / Size 2933180441。日志见 [evidence/oracle-linux-7zz-test.log](../evidence/oracle-linux-7zz-test.log)。

**对 03 的输入：**

1. 归档本身完好，缺的只有一个 coder：`0x4F71101 ZSTD`。ARM64/BCJ/ARM 过滤器 7-Zip 主线自带，无需另补。
2. Linux 版 7zz + Docker 是一个可用的**参照实现（oracle）**：03/04 的原生产物可拿它逐文件对 CRC。它不满足"在 macOS 上解开"的目的地（依赖 Linux VM），所以不终结本图，只作校验基准与兜底。
3. 地图 Notes 中"`source/` 是完整 NanaZip 克隆"有误：`source/` 是空目录（已删除），克隆在 `NanaZip/`（上游 M2Team/NanaZip @ 93e5e4f7，现以 submodule 固定）。
