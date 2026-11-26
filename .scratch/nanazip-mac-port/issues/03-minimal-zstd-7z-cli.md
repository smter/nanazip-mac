# 03: minimal-zstd-7z-cli

Type: prototype

Blocked by: 01, 02

## Question

基于 01/02 的结论，在 macOS 上编译产出一个能解 ZSTD-7z（含 BCJ 过滤链）的最小命令行工具。原型形态优先：复用现有 7z.so/7z 框架补 codec，还是裁剪 NanaZip 解码核心单独链接。验收：能列出并试解一个小型 ZSTD-7z 样例。

## Answer

（待认领）
