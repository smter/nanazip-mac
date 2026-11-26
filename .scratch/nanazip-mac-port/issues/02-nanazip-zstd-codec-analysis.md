# 02: nanazip-zstd-codec-analysis

Type: research

Status: done

Blocked by: None (can start immediately)

## Question

分析 source/ 中 NanaZip 代码：ZSTD codec 在 7z 解码管线中的位置（coder id、注册方式）、编译依赖（zstd 库版本、C++ 层封装）、ARM64 BCJ 是否随 codec 一起提供、以及在 macOS/clang 下抽出一个最小解码 CLI 的可行路径。产出：可编译的源码清单 + 预估工作量。

## Answer

**结论：NanaZip 的 ZSTD 解码就是 7-Zip ZS 的 `NCompress::NZSTD::CDecoder`，注册在 NanaZip.Core 里；整个命令行 + Core 的源码本身已带 POSIX 分支，缺的只是构建系统和三处 Windows 胶水。不需要"抽最小解码器"，直接按上游 vcxproj 的清单整体编译更省事。**

事实（均对 `NanaZip/` @ 93e5e4f7 核对）：

- **coder id 与注册**：`NanaZip.Core/Extensions/ZSCodecs/ZstdRegister.cpp` 用 `REGISTER_CODEC_E(ZSTD, NCompress::NZSTD::CDecoder(), NanaZip::Core::Extensions::ZstdEncoder(), 0x4F71101, "ZSTD")` 注册。解码器是 Tino Reichardt 的原版 (`ZstdDecoder.cpp/.h`，280+104 行)，编码器是 NanaZip 自己重写的 (`ZstdEncoder.cpp/.hpp`)。
- **管线位置**：7z 归档处理器（`Archive/7z`）按 folder 的 coder 列表经 `CreateCoder.cpp` 按 method id 查表建 coder；ZSTD 是普通 `ICompressCoder`，与 LZMA2 同级，无特殊路径。
- **ARM64 BCJ 不随 codec 提供，而是 7-Zip 主线自带**：`Compress/BranchRegister.cpp` 的 `REGISTER_FILTER_E_BRANCH(0xa, ARM64, "ARM64", 3)`，BCJ(x86)/ARM 同在此文件。它们都在 NanaZip.Core 的 vcxproj 清单里。
- **依赖**：zstd 库是 `NanaZip.Codecs/Zstandard` 内置的 **v1.6.0**（含 legacy v01–v07）；Windows 上 Core.dll 从 NanaZip.Codecs.dll 导入 `ZSTD_*`/`LZ4_*`/`XXH*` 符号（见 `NanaZip.Codecs.def`）。SquashFS 处理器另需 `lz4.h`，zstd 内部需 `xxhash.h`，三者都在 `NanaZip.Codecs/{Zstandard,LZ4,xxHash}`。
- **7-Zip 基线**：`NanaZip.Core` 与 `NanaZip.Universal` 各带一份 7-Zip **26.06** 源码树（与上游 ip7z/7zip tag 26.06 同版本），`#ifdef _WIN32 … #else` 的 POSIX 分支保留完整。
- **缺口清单**（对照上游 `CPP/7zip/UI/Console/makefile.gcc` 与 `Bundles/Format7zF/Arc_gcc.mak`）：
  1. 无任何 makefile——NanaZip 只有 MSBuild 的 vcxproj。
  2. 上游仅 POSIX 用到、NanaZip 删掉的 3 个文件：`CPP/Common/MyWindows.cpp`、`MyGuidDef.h`、`C_FileIO.h`。
  3. NanaZip 自己加的 Windows 胶水：`<K7Base.h>`（策略查询 + 进程缓解，6 个函数）、`<Mile.Helpers.Base.h>`（LoadCodecs.cpp 里 include 了但未使用）、`<Mile.Project.Version.h>`（MSBuild 生成的版本串）、`<Mile.Mobility.Portable.Types.h>`（MIT，纯头文件，本身跨平台）。
  4. NanaZip 改动里 6 处没考虑 POSIX 的代码：`ExitProcess`、`_BitScanReverse`/`<intrin.h>`、`<Windows.h>`、把 `UString`/宽字面量直接拼到 `FString`（POSIX 下 FString 是窄串）、`ERROR_INVALID_DATA`/`ERROR_HANDLE_EOF`、硬编码 `.dll` 模块名。

**可编译源码清单**：不手抄——由 `NanaZip.Universal.Console.vcxproj`（81 项）与 `NanaZip.Core.vcxproj`（275 项）的 `<ClCompile Include>` 直接生成，再按上游 makefile.gcc 的规则去掉 4 个纯 Windows 文件（FileSystem/Registry/MemoryLock/DllSecur）、加回 MyWindows.cpp 与 Synchronization.cpp。

**工作量预估 vs 实际**：预估半天；实际在 [03: minimal-zstd-7z-cli](03-minimal-zstd-7z-cli.md) 中约 40 分钟完成（补丁 82 行增 / 10 行删，垫片 2 个文件）。

**没有采用的路径**：从 mcmilk/7-Zip-zstd 另起炉灶编译（会得到一个不是 NanaZip 的二进制，偏离整体移植目的地）；裁剪出只含 7z+ZSTD 的最小解码器（清单要手工维护，上游同步时必坏）。
