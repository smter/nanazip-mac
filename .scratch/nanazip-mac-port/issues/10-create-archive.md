# 10: create-archive

Type: task

Status: done

Blocked by: 08

## Question

新建归档：把文件/文件夹拖进来或从菜单选，选格式（7z/zip/tar…）、压缩方法（含 ZSTD）、级别、密码，带进度与取消。验收：产出的归档用 oracle（Linux 7-Zip ZS）解开后与源目录逐字节一致。

## Answer

**完成。** 文件 > 新建归档…（⌘N）、欢迎窗口的"New Archive…"按钮、或把文件夹拖进应用，都会打开新建归档窗口：左边是要压缩的条目（可拖入、+/− 增删），右边选格式（7z / ZIP / TAR）、方法、级别、密码与"同时加密文件名"，点 Create… 选保存位置后开始，底栏显示进度并可取消。

分层与数据形状：
- 引擎：`nz_create(archivePath, inputs, options, callbacks)`，直接复用 7-Zip 的 `UpdateArchive`（命令行 `a` 命令走的同一条路）。方法/级别等以引擎自己的属性名传入（即命令行 `-m` 后面那些）。
- `NanaZipKit`：`ArchiveFormat` 是一张表——每种格式有哪些方法、支不支持密码、支不支持加密文件名；界面上能选什么全部从这张表来，所以"TAR 带密码"这类非法组合在界面上选不出来。`CreationRequest` 把选择翻译成引擎属性。
- `NanaZipUI`：`CreationSession`（输入列表、选项、进度、结果）+ `NewArchiveView`。

验收证据（已并入 `mac/check.sh`，本次 253 项全过，[evidence/10-check.log](../evidence/10-check.log)）：
- **oracle 往返**：原生引擎造 9 个归档（7z × ZSTD/LZMA2/PPMd/不压缩/加密文件名，ZIP × Deflate/ZSTD/AES，TAR），在 Docker 里用 Linux 7-Zip ZS 解开，与源目录 `diff -r` 全同。[evidence/10-create-roundtrip.log](../evidence/10-create-roundtrip.log)
- **经界面模型创建的归档同样过 oracle**：`CreationSession` 造的 `created.7z`（Zstandard + 加密文件名）由参照实现用密码解开，与源逐字节一致。
- 界面表里的每一种 格式×方法 组合（9 种）各造一个归档：能打开、校验通过、实际使用的就是所选方法、文件确实被加密；7z 开了"加密文件名"后无密码打不开。
- 两次密码不一致时不能创建；切到 TAR 时方法和密码自动失效；重复添加同一条目只列一次；目标已存在时，新归档写完整之后才替换旧文件，目录里不留半成品。
- 截图：[空状态](../evidence/10/14-new-archive-empty.png) · [密码不一致](../evidence/10/15-new-archive-mismatch.png) · [填好](../evidence/10/16-new-archive.png) · [完成](../evidence/10/17-new-archive-done.png)

过程中发现的两件事：
1. ZIP 带密码而不指定加密方式时，引擎默认用 **ZipCrypto**（早已被攻破）。Swift 层对 ZIP 一律加 `em=AES256`，并有断言守着。这是因为测试脚本的一个 bug（`VAR=x 函数` 在 sh 里会把变量留到后面的调用）意外把密码带给了不该加密的归档，才从 oracle 的输出里看出来的；脚本已改为显式传密码。
2. 压缩时打不开的单个文件按 7-Zip 惯例跳过并记入失败列表，归档照常生成；读到一半出错则中止。

未实测（同工单 08）：保存面板、拖放手势、+ 号的打开面板——都需要鼠标。

没做的（留在雾里）：向已有归档添加/删除条目、分卷、自解压、tar.gz/tar.zst 这类两层格式的一步创建、更细的参数（字典大小、线程数、固实块大小）。
