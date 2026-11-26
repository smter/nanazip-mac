# 09: app-bundle-and-integration

Type: task

Status: done

Blocked by: 08

## Question

把应用装成一个像样的 .app：图标、Info.plist 文档类型（双击 .7z/.zip/.rar 等用它打开）、拖放归档到窗口或 Dock 图标、内置命令行、ad-hoc 签名。验收：`open -a` 带归档路径能打开；`codesign --verify` 通过。

## Answer

**完成。** `mac/build-app.sh` 产出 `build/mac/NanaZip.app`：

```
Contents/MacOS/NanaZip              应用
Contents/Frameworks/NanaZip.Core.so 引擎模块（应用与命令行共用）
Contents/Helpers/nanazip            命令行（旁边的 NanaZip.Core.so 是指向 Frameworks 的软链接）
Contents/Resources/NanaZip.icns     应用图标
Contents/Resources/ArchiveFile.icns 归档文档图标
Contents/Info.plist                 由 make-info-plist.py 生成
```

各项与证据：
- **图标**：用上游 `Assets/OriginalAssets` 的 1024 px 原图，只缩放并加透明边距，不改图形——该图标是 CC BY-ND 4.0（署名、禁止演绎），所以没有给它加 macOS 的圆角底板；署名写在关于面板的 Credits 里。渲染结果见 [evidence/09/welcome-with-icon.png](../evidence/09/welcome-with-icon.png)（系统自动给非标准形状的图标垫了灰色底板）。
- **文档类型**：23 个系统已有类型标识的格式按 UTI 认领，17 个系统不认识的扩展名按扩展名认领，全部 `LSHandlerRank = Alternate`。
- **不抢默认应用**：`mac/test/file-associations.sh` 在注册前后各查一遍 40 个扩展名的默认应用——全部出现在"打开方式"里；原本有默认应用的（如 .7z/.zip → 归档实用工具，.rar/.zst/.001 → The Unarchiver）一个都没变；原本没有默认应用的（.cab/.wim/.vhdx/.tzst 等）现在默认是 NanaZip。日志 [evidence/09-file-associations.log](../evidence/09-file-associations.log)。
- **`open -a` 带归档路径**：`open -n -W -a NanaZip.app --env NANAZIP_UI_CHECK_DIR=… chain.7z` 经 LaunchServices 投递打开事件，应用打开了该归档窗口并把它记进"最近打开"（自检导出的菜单树里可见）。
- **拖放**：欢迎窗口和归档窗口都接受拖入的文件 URL；拖到 Dock 图标走的是同一个 `application(_:open:)`。拖放手势本身无法从本会话驱动，未实测。
- **内置命令行**：`Contents/Helpers/nanazip` 可直接运行；经 PATH 里的软链接启动也能找到模块（为此修了上游只看 `argv[0]` 的问题：macOS 上改用 `_NSGetExecutablePath` + `realpath`）。
- **签名**：ad-hoc 签名，`codesign --verify --deep --strict` 通过。

走过的弯路：第一版给 zst 等格式声明了自有类型标识（`UTImportedTypeDeclarations`），结果 NanaZip 成了这些新标识的唯一认领者，`.zst` 的默认应用从 The Unarchiver 变成了 NanaZip。发现后改为按扩展名认领，并把"注册前后默认应用不变"做成了上面的脚本。

**对这台机器做的仓库之外的改动**：用 `lsregister -f` 把 `build/mac/NanaZip.app` 注册进了 LaunchServices（现在仍是注册状态），所以 Finder 的"打开方式"里会出现 NanaZip，且上面列的那些原本无默认应用的扩展名双击会用它打开。撤销：`/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -u ~/Project/nanazip-mac/build/mac/NanaZip.app`。

没做的：Developer ID 签名与公证（需要你的 Apple 开发者账号）、装到 /Applications、把命令行链接进 PATH——都留给你决定。
