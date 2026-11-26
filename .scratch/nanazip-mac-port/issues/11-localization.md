# 11: localization

Type: task

Status: done

Blocked by: 08

## Question

界面中文化：系统语言为简体中文时，应用界面（菜单、按钮、表头、提示、错误信息）全部显示中文，日期与大小格式随之一致；英文系统下显示英文。验收：一个脚本列出源码里所有面向用户的字符串键并与 `zh-Hans.lproj/Localizable.strings` 比对，无缺失；中英两种语言各渲染一张主窗口图。

## Answer

**完成。** 应用带英文（源语言）和简体中文两套界面，跟随系统语言；日期与大小格式随之一致（此前未打包运行时出现的"英文界面 + 中文日期"混排是因为没有声明任何本地化）。

- 译文在 `mac/app/Resources/zh-Hans.lproj/Localizable.strings`，156 条。用词沿用上游 NanaZip 自己的 zh-Hans 资源（`NanaZip.Modern/Strings/zh-Hans`）：压缩包、解压缩、固实、极速/快速/标准/最大/极限压缩、压缩等级、加密文件名、密码不匹配。
- **键从哪来**：不手工维护清单。Swift 编译器的 `-emit-localized-strings` 列出它在源码里看到的每一个本地化字符串；引擎 C++ 里给用户看的句子用 `NZ_TEXT("…")` 标记。`check-localization.py` 把这两者的并集与译文文件比对：缺译、多余（界面已不再显示的）、占位符个数不一致都算失败。负对照：删掉一条、加一条多余的，脚本报 2 个问题并以 1 退出。
- 引擎报的错误（"Data error. Wrong password?" 等 23 句固定英文）在显示前查表翻译；带冒号后缀的（"Can't open the file: <系统错误>"）只翻前半句，系统错误文本保持原样。
- 系统自带的部分（打开/保存面板、搜索无结果、Edit 菜单里系统追加的项）由 macOS 按应用语言自动本地化。

证据（已并入 `mac/check.sh`，本次 287 项全过，[evidence/11-check.log](../evidence/11-check.log)）：
- 真实 .app 分别以 `-AppleLanguages (en)` / `(zh-Hans)` 启动自检：[中文主窗口](../evidence/11/app-zh-Hans.png) · [英文主窗口](../evidence/11/app-en.png) · [中文欢迎窗口](../evidence/11/welcome-zh-Hans.png) · [中文菜单树](../evidence/11/menu-zh-Hans.txt) · [英文菜单树](../evidence/11/menu-en.txt)
- 中文下的其他界面：[新建压缩包](../evidence/11/new-archive-zh-Hans.png) · [覆盖询问](../evidence/11/overwrite-zh-Hans.png) · [失败列表](../evidence/11/failures-zh-Hans.png) · [解压完成](../evidence/11/extract-report-zh-Hans.png)

已知的小瑕疵：
- 种类列的文字来自系统的类型描述，系统怎么叫就怎么显示（例如 .bin 显示为"MacBinary 归档"，.md 显示"Markdown"）；没有系统描述的扩展名显示"XXX 文件"。
- 方法名（Zstandard、LZMA2…）和格式名不翻译，属专有名词。
- 关于面板的 Credits 目前只有英文。
- 译文是我写的，没有经过母语审校之外的第二人核对；上游的其他 30 多种语言没有搬——上游资源是 WinRT 的 .resw，键与这里的界面不对应，无法机械转换。
