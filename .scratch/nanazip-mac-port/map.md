# Map: NanaZip macOS 移植（短期里程碑：解压 SeavenDays.7z）

## Destination

NanaZip 完整移植到 macOS（可用的 mac 应用）。本地图的第一个里程碑是短期目标 A：在 macOS 上解开 ZSTD-7z 编码的压缩包（验收用例：~/Downloads/SeavenDays.7z，其 codec 链含容器内 ZSTD + ARM64 BCJ，官方 7zz 26.06 / p7zip 17.05 / py7zr 均失败）。达成 A 后重开地图为整体移植找路。

## Notes

- 工具资源：`NanaZip/` 是上游 M2Team/NanaZip 克隆（submodule 固定在 93e5e4f7）；`~/Project/` 下的 7z/7z.so/7zz 是 7-Zip ZS 26.05 的 Linux aarch64 ELF，只能在 Docker 里当 oracle 用
- 已验证的失败路径（勿重试）：系统 p7zip 17.05（不支持容器内 ZSTD）、官方 7zz 26.06（仅支持独立 .zst）、py7zr 1.1.4 + 属性补丁（缺 ARM64 BCJ 过滤器，Python lzma 无 FILTER_ARM64）
- Docker（colima）可用，但 /tmp 不挂载，只能挂 /Users 下路径
- 备选路径：从 mcmilk/7-Zip-zstd 源码编译（无 mac 官方包）；优先用 NanaZip 自带代码
- 完成每个 ticket 后在 map.md 的 Decisions so far 追加一行（gist + 链接）

## Decisions so far

- [01: inventory-mac-build](issues/01-inventory-mac-build.md): ~/Project 下的 7z 产物是下载的 7-Zip ZS 26.05 Linux aarch64 ELF，mac 上不可执行；Docker 内实测能完整校验 SeavenDays.7z（只缺 ZSTD 一个 coder），用作 oracle
- [02: nanazip-zstd-codec-analysis](issues/02-nanazip-zstd-codec-analysis.md): ZSTD(0x4F71101) 注册在 NanaZip.Core/Extensions/ZSCodecs，ARM64/BCJ/ARM 是 7-Zip 主线自带；源码 POSIX 分支完整，缺的是构建系统 + K7Base/Mile 胶水 + 6 处非 POSIX 代码，按 vcxproj 清单整体编译即可
- [03: minimal-zstd-7z-cli](issues/03-minimal-zstd-7z-cli.md): 不裁剪也不补 7z.so：按上游 vcxproj 清单用 clang 整体编出原生 `nanazip` + `NanaZip.Core.so`（补丁 82 行 + K7Base 垫片），3 个 ZSTD 样例往返逐字节一致
- [04: extract-seavendays](issues/04-extract-seavendays.md): 原生 `nanazip x` 3.7 秒解出 2.8G；15057 文件全量 CRC32 与归档头一致，`git fsck` 通过——里程碑 A 达成

## Not yet specified

- 整体移植的架构决策：UI 框架（AppKit/SwiftUI？）、7z 引擎与应用的分层方式、打包/签名/分发方式——待里程碑 A 达成后展开
- NanaZip 在 Windows 上依赖 MSVC/WinRT 的部分如何在 clang/macOS 上替代——范围未知，先入雾

## Out of scope

（暂无）
