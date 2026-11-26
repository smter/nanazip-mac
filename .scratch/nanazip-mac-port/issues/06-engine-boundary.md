# 06: engine-boundary

Type: prototype

Status: ready-for-agent

Blocked by: None (can start immediately)

## Question

应用如何调用 NanaZip 引擎？候选：(a) 把 `nanazip` 命令行当子进程，解析其文本输出；(b) 进程内：用一层 C 接口包住 7-Zip 的 UI/Common（OpenArchive/Extract 及其回调），Swift 直接调用。比较标准：1.5 万条目的列目录耗时、进度与取消的精度、密码/覆盖等交互回调是否可表达、坏归档对应用稳定性的影响、要维护的代码量。各做一个最小原型后定夺。

## Answer

（待认领）
