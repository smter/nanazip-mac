# 06: engine-boundary

Type: prototype

Status: done

Blocked by: None (can start immediately)

## Question

应用如何调用 NanaZip 引擎？候选：(a) 把 `nanazip` 命令行当子进程，解析其文本输出；(b) 进程内：用一层 C 接口包住 7-Zip 的 UI/Common（OpenArchive/Extract 及其回调），Swift 直接调用。比较标准：1.5 万条目的列目录耗时、进度与取消的精度、密码/覆盖等交互回调是否可表达、坏归档对应用稳定性的影响、要维护的代码量。各做一个最小原型后定夺。

## Answer

**选 (b)：进程内 C 接口。** 应用静态链接 `libNanaZipEngine.a`（命令行前端去掉 Console 层的那批目标文件 + 一层 C 接口 `mac/engine/NanaZipEngine.{h,cpp}`），运行时照旧 `dlopen` 同目录的 `NanaZip.Core.so`。这和 Windows 上 NanaZip 文件管理器与 Core.dll 的关系一致。

两个原型的实测对比（SeavenDays.7z，17381 条目）：

| | (a) 子进程 + 解析文本 | (b) 进程内 C 接口 |
|---|---|---|
| 打开并列出全部条目 | 50 ms 启动读取 + 26 ms 解析 3.9 MB 文本 | 10–22 ms 打开 + 5–9 ms 取 17381 条 |
| 进度 | 管道下全程只吐 9 次更新，格式是给终端看的退格串 | 回调带字节数与当前路径，引擎侧限流到 30 ms 一次（校验全程 50 次） |
| 取消 | 只能杀进程 | 回调返回 false，引擎在下一个检查点 `E_ABORT`；实测 1 GB 处取消，已写出 993 M 后干净返回 |
| 密码 | 非终端下不提问，直接报"Wrong password?"；只能预先放进 `-p` 参数（`ps` 可见） | 需要时回调索取；头加密/数据加密 × 无密码/错密码/对密码 六种情形状态码各不相同 |
| 覆盖询问 | 只能预先选定策略 | 回调逐个询问，带双方大小与时间 |
| 坏归档搞崩引擎 | 应用不受影响 | 应用一起崩 |
| 要维护的代码 | 文本解析器，跟着 CLI 输出格式变 | 约 480 行 C++，依赖 7-Zip `UI/Common` 的内部接口 |

子进程方案在速度上并不差，输在交互：密码、覆盖询问、进度这三样正是"界面好用"的核心，文本协议表达不了。它唯一的优势是崩溃隔离。

接口形状（`NanaZipEngine.h`）：`nz_initialize`、`nz_open`/`nz_close`、`nz_archive_info`、`nz_get_item`、`nz_extract`（校验、平铺、覆盖策略用 flags；`stripPrefix` 用于把子目录解成顶层）。回调四个：password / progress / overwrite / failure。目录树由 Swift 侧从扁平路径建，引擎不管。

实测证据：[evidence/06-engine-probe.log](../evidence/06-engine-probe.log)；经此接口全量解压后用 `verify-extract.py` 核对 15057 个文件 CRC 全部一致。探针源码 `mac/engine/test/engine-probe.c`，随 `make` 构建。

顺带修掉的一个 bug：限流器初值用了 `time_point::min()`，减法溢出导致进度回调一次都不触发（首轮探针 `progressCalls=1` 暴露）。

可推翻之处：若日后要沙盒化或上架，或坏归档崩溃成为实际问题，把引擎挪进 XPC 服务即可——C 接口不变，只是调用方换成服务进程。已记入雾区。
