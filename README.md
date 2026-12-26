# P11 Packager

P11 Packager 使用你提供的官方 Windows 安装包，在本机生成中文「鹏实 e.app」。支持 Apple Silicon 和 macOS 15.0 及以上。macOS 15 使用 Wine 10.0。macOS 26.4 及以上可选择 Wine 10.0 或 11.0，默认使用 11.0。导出后，从 Finder 打开「鹏实 e.app」即可使用客户端。

## 首次导出

1. 解压 `P11-Packager-macOS-arm64.zip`，打开「P11 Packager.app」。在窗口顶部确认「目标 APP」所在的文件夹。默认是「应用程序」，也可点「选择文件夹…」改用可写的目录。
2. 将官方 Windows EXE 拖到「Windows 安装包」，或点「选择 EXE…」用系统文件面板选取。窗口显示文件名后，点「导出 APP」。
3. 等待窗口显示完成。工具会自动打开生成的「鹏实 e.app」。也可点「在 Finder 中显示」找到成品。以后从 Finder 双击同一个应用。

首次缺少选定的 MetalSharp Wine 时，工具下载约 1.40 GB 的官方归档，核对长度、SHA-256 和厂商代码签名。3.4.0.2803 x64 使用兼容安装。工具识别其 NSIS 安装包，使用经校验的 7-Zip 在独立前缀中展开客户端、会议和文档组件。导出时在本机从安装包提取客户端徽标。若提取失败，窗口会显示原因并保留通用图标。

P11 Packager 发行包包含打包工具和通用素材。请自行准备官方 Windows 安装包。客户端资料保存在 `~/Library/Application Support/P11 Generator/Clients/`，同一数据根内的 `Wine/` 保存引擎缓存。成品关联到导出时的绝对路径和资料目录，请保留这两处。

## 更新

- **P11 Packager**。打开工具窗口，点底部「检查更新」。有新版本时可以查看版本和说明，确认后由工具验证发行签名、安装并重启。
- **P11 Packager**。打开工具窗口，点底部「检查更新」。有新版本时可以查看版本和说明，确认后由工具验证发行签名、安装并重启。
- **Windows 客户端**。在客户端内打开「设置 → 关于 → 检查更新」，按其提示安装和重启。

工具会记住最近选过的文件夹。如果「应用程序」中已有可识别的成品，会优先显示该位置。更新前请确认目标。同名文件占位时可以选择其他文件夹。

## 从源码打包小包

安装 Xcode 命令行工具和 Homebrew 的 mingw-w64、bison、gettext、Python 3，在仓库根目录运行：

```sh
./package.sh
```

脚本生成 `dist/P11 Packager.app`、`dist/P11-Packager-macOS-arm64.zip` 和同名 `.zip.sha256`。从仓库根目录复核 ZIP。

```sh
(cd dist && shasum -a 256 -c P11-Packager-macOS-arm64.zip.sha256)
```

工具自更新按名称查找 `P11-Packager-macOS-arm64.zip` 和 `P11-Packager-macOS-arm64.zip.sig`。请将两个附件放在同一个正式 Release 中。

首次构建会下载并校验两个版本的 Wine 源码和 llvm-mingw，使用 scripts/build-attachment-shell.sh 编译原生附件模块。模块只处理聊天文件缓存目录下的打开请求。修改补丁后请重新运行此脚本。

本地构建无需发行私钥。维护者生成用于工具自更新的签名附件时，可以向打包脚本传入对应的发行私钥。`Resources/Settings.plist` 维护 Wine 和 7-Zip 的来源及校验值，也记录工具更新源。`Resources/UpdatePublicKey.txt` 保存发行公钥。

## 客户端与系统记录


- 早期版本的 P11 Packager 已在 Mac mini（Apple M6）、macOS 27.2.1 上从官方 3.4.0.2803 x64 导出成品。实际工具窗口完成选包、导出和原位更新，成品可从 Finder 独立打开。本轮客户端到达中文服务器设置窗口，随后提示服务器设置失败。[实机记录](VALIDATION.md)
- 早期 P11 启动器曾在同一台 Mac 上运行 3.4.0.2803 x64。用户完成登录后，客户端提供并应用了 **3.5.0.4411 x64**。重启后的关于页和运行模块均确认该版本，再次检查显示已是最新。
- 1.1.3 使用官方 3.5.0.4411 在无账号、独立前缀复测冷启动、重复打开、设置窗口、隐藏和最小化恢复、关闭及退出，全部通过。实际服务器设置失败仍会显示网络设置。[实机记录](VALIDATION.md)
- 1.1.4 针对官方 3.5.0.4411 增加企业配置 HTTPS 重试余量至四次。生成应用在本机精确校验并备份原版网络模块后才生成兼容副本。实测前四次 HTTPS 请求均失败，第五次取得配置并显示登录二维码。[实机记录](VALIDATION.md)
- 1.1.5 修复 3.5.0.4411 内置文档白屏。应用从完整官方 Wine 缓存指定 MoltenVK 驱动清单，恢复 Chromium 所需的 Vulkan 表面扩展。中文启动、文档标题、编辑工具栏及两次聊天和文档往返已在 Mac mini 复测。[实机记录](VALIDATION.md)
- 1.1.6 修复 macOS Quit 后 Dock 和 Wine 进程残留。客户端确认结束 Windows 会话后，启动器负责完整退出。普通关闭窗口后的 Dock 重开及隐藏窗口恢复均通过复测。[实机记录](VALIDATION.md)
- 历史 r6 的验证基线为鹏实 e Windows 客户端 3.5.0.4411 x64。Windows 11 虚拟机曾通过客户端内更新下载该版本并逐文件核对缓存，当时尚未应用。该缓存中的主程序和文档运行时与 r6 同版本文件内容有差异。
- 早期版本以 macOS 26.4 为构建目标；此次硬件运行记录限于 macOS 27.2.1。其余客户端及系统版本待测。

历史版本更新至 3.5.0.4411 后曾出现内置文档白屏。跨 R6、P11 和完整官方 Wine 的对照最终定位到薄启动布局缺失的 Vulkan 驱动清单发现路径。1.1.5 已完成白屏修复验收，1.1.6 进一步完成登录后文档会话及异常后台进程的退出验收。详见 [验证记录](VALIDATION.md)。

Mac mini 本地工程的维护入口为 `MAC_MINI_HANDOFF.md`，按症状列出 P11 已有源码、r6 解法、适用环境与复测结果。旧版构建步骤和失败尝试见同目录的 `NOTES.md`。

## 许可

启动器自有代码采用基于 UCLA TDG-Attribution-NonCommercial-NoDistrib 模板的适配许可。任何人可为自己的非商业研究或评估运行和修改。再分发原版或修改版须先取得相应权利人的书面许可。软件按现状提供。详情见 [LICENSE](LICENSE)。Windows 客户端、Wine、7-Zip 和各自标识适用各自权利条款。
