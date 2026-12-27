# P11 Packager

P11 Packager 使用你提供的官方 Windows 安装包，在本机生成中文「鹏实 e.app」。支持 Apple Silicon 和 macOS 15.0 及以上。新导出时自动检测系统版本。macOS 15.0 至 26.3 使用 Wine 10.0，macOS 26.4 及以上默认使用 Wine 11.0。若 Parallels 中的 Wine 11.0 无法初始化，可以手动选择 10.0。导出后，从 Finder 打开「鹏实 e.app」即可使用客户端。

## 首次导出

1. 解压 `P11-Packager-macOS-arm64.zip`，打开「P11 Packager.app」。在窗口顶部确认「目标 APP」所在的文件夹。默认是「应用程序」，也可点「选择文件夹…」改用可写的目录。
2. 将官方 Windows EXE 拖到「Windows 安装包」，或点「选择 EXE…」用系统文件面板选取。窗口显示文件名后，点「导出 APP」。
3. 等待窗口显示完成。工具会自动打开生成的「鹏实 e.app」。也可点「在 Finder 中显示」找到成品。以后从 Finder 双击同一个应用。

首次缺少选定的 MetalSharp Wine 时，工具下载约 1.40 GB 的官方归档，核对长度、SHA-256 和厂商代码签名。3.4.0.2803 x64 使用兼容安装。工具识别其 NSIS 安装包，使用经校验的 7-Zip 在独立前缀中展开客户端、会议和文档组件。导出时在本机从安装包提取客户端徽标。若提取失败，窗口会显示原因并保留通用图标。

P11 Packager 发行包包含打包工具和通用素材。请自行准备官方 Windows 安装包。客户端资料保存在 `~/Library/Application Support/P11 Generator/Clients/`，同一数据根内的 `Wine/` 保存引擎缓存。成品关联到导出时的绝对路径和资料目录，请保留这两处。

## 更新

- **P11 Packager** 每次启动时在后台检查一次正式发行版。发现新版本后显示更新说明，确认后下载、验签、原位替换并重启。也可以点「检查更新」手动检查。自动检查失败时，可将鼠标停在按钮上查看原因。
- **已导出的「鹏实 e.app」** 先正常退出客户端，再选择它所在的文件夹，点「更新 APP」。更新会沿用原引擎，保留资料和图标。
- **Developer ID 签名的独立版** 从构建 17 起，每次启动会在运行 Wine 前检查一次 [GitHub 独立版更新](https://github.com/Qianli-Ma/P11_for_mac/releases/tag/p11-standalone)。发现更高构建号时，自动下载当前 Wine 版本对应的小包和签名。验证小包和重组后的整份应用后，在原位置替换、重新启动。保留原 Wine、Windows 程序和个人资料。检查、下载或验签失败会继续打开原版，从构建 18 起可在「关于鹏实 e Mac」查看本次检查结果。
- **构建 15 和 16 的签名独立版** 先运行一次完成初始化，退出后用构建 18 或更新的 P11 Packager 选择原文件夹，点「更新 APP」。这一步只需做一次，无需重新提供 EXE。请保留原版备份，勿用只支持本机临时签名的旧测试工具覆盖签名版。
- **本机临时签名的独立版** 仍由 Packager 在本机更新，不会自动安装 Developer ID 小包。请保留对应的资料目录和原有 Wine 版本。
- **Windows 客户端** 在客户端内打开「设置 → 关于 → 检查更新」，按提示操作。

工具会记住最近选过的文件夹。如果「应用程序」中已有可识别的成品，会优先显示该位置。更新前请确认目标。同名文件占位时可以选择其他文件夹。

## 更新日志

- **1.2.2 独立版（构建 18）** 内置 Wine 10.0 和 11.0 的 Developer ID 独立版支持签名小包自更新。在菜单栏右侧点「鹏实 e → 关于鹏实 e Mac」，可查看本次更新检查结果、Mac 版本和构建号、Windows 客户端版本、打包工具、Wine、打包方式、应用签名和系统版本。独立版构建 18 未提交 Apple 公证。

- **[1.2.2](https://github.com/Qianli-Ma/P11_for_mac/releases/tag/v1.2.2)** 每次启动自动检查更新。切换到新导出目录时重新按系统版本选择 Wine。
- **[1.2.1](https://github.com/Qianli-Ma/P11_for_mac/releases/tag/v1.2.1)** 支持 macOS 15 和双引擎。聊天缓存的文件打开请求交给 macOS 默认应用处理。首次公开发布。
- **1.2.0** 支持 Developer ID 签名、公证和发行包验签。更新后自动重启。
- **1.1.7** 验证官方 3.4.0.2803 安装包的导出、原位更新和缓存复用。
- **1.1.6** 修复退出后 Dock 图标和 Wine 进程残留。
- **1.1.5** 修复 3.5.0.4411 内置文档白屏。
- **1.1.4** 增加企业配置 HTTPS 请求的重试次数。
- **1.1.3** 验证窗口隐藏、最小化和 Dock 重开。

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

### 生成独立版更新

递增 `Resources/Info.plist` 的构建号并运行 `./package.sh`。使用与已发独立版相同的 Developer ID，分别以两个 Wine 版本的原版应用为输入，为每个版本指定单独的空输出目录。

```sh
P11_SIGN_IDENTITY="$identity" scripts/build-standalone-update.sh "$old_app" "$output_dir" "$update_private_key"
```

脚本生成重签的完整应用和一对小包附件。只将两个版本的 `.zip.sig` 和 `.zip` 上传到固定的 `p11-standalone` 预发布，先上传签名，再上传对应 ZIP。保留原有构建的附件。小包只替换启动器、重启助手、公钥、应用信息和签名清单。更新内置 Wine 或 Windows 安装资源需要另行提供完整应用。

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
