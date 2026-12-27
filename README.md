# P11 Packager

P11 Packager 借助 Wine 在 Mac 上运行 Windows 版鹏实 e。只需在本机打包一次，以后直接从 Finder 打开 `鹏实 e.app` 即可。

**[下载最新版 P11 Packager（ZIP）](https://github.com/Qianli-Ma/P11_for_mac/releases/latest/download/P11-Packager-macOS-arm64.zip)** · [首次使用](#首次使用) · [更新已有应用](#原位更新已有应用) · [常见问题](#常见问题) · [所有版本](https://github.com/Qianli-Ma/P11_for_mac/releases)

## 首次使用

- **系统要求**　搭载 Apple 芯片的 Mac，运行 macOS 15.0 或更高版本。
- **另需准备**　鹏实 e 官方 Windows 安装包（`.exe`）。下载的 ZIP 仅包含打包工具。

1. 解压 ZIP，双击打开 `P11 Packager.app`。
2. 在 **「目标 APP」** 下确认保存位置。默认是「应用程序」，也可以点「选择文件夹…」改到其他可写位置。
3. 将 `.exe` 拖到 **「Windows 安装包」** 区域，或点「选择 EXE…」选取文件。
4. 保留默认的 Wine 版本，点 **「导出 APP」**。首次使用该版本时会自动下载约 1.4 GB 的运行环境。若弹出 Windows 安装窗口，请按提示完成安装。

导出成功后，工具会自动打开 `鹏实 e.app`。如果没有自动打开，点「在 Finder 中显示」，再双击应用。

> [!IMPORTANT]
> **请勿移动或重命名在本机导出的 `鹏实 e.app`。** 启动时会检查应用路径和资料目录。若已移动或改名，请把应用放回原处并恢复原名。

## 如何更新

| 想更新什么 | 在哪里操作 |
| --- | --- |
| P11 Packager 打包工具 | 启动时自动检查，也可点「检查更新」。有新版本时，点「安装并重新启动」。 |
| 自行打包版 | 退出鹏实 e，在 P11 Packager 中点「更新 APP」。 |
| 独立安装版 | Developer ID 签名版从构建 17 起每次启动自动检查。旧构建和临时签名版见[独立安装版更新](#独立安装版更新)。 |
| 鹏实 e Windows 客户端 | 在鹏实 e 中打开「设置 → 关于 → 检查更新」。 |

### 原位更新已有应用

**P11 Packager 里的「检查更新」只升级打包工具本身。** 要让已导出的 `鹏实 e.app` 使用新版启动器，还需点「更新 APP」。无需重新选择 `.exe`，也不用重新导出。

旧版 P11 也可以原位更新，前提是工具能唯一确定原资料目录。要直接更新到带新版菜单的独立安装版，请使用 **P11 Packager 1.2.4 或更高版本**。

1. 从菜单栏选择 **「鹏实 e → 退出 鹏实 e」**。如果只关闭窗口，更新时可能会提示「资料正在使用」。
2. 在 P11 Packager 的「目标 APP」下确认**应用所在的文件夹**。如果路径不对，点「选择文件夹…」更改。例如，应用位于 `/Applications/鹏实 e.app` 时，就选「应用程序」。
3. 确认提示中显示的更新方式和 Wine 版本，点 **「更新 APP」**。

更新后，工具会尝试自动打开原位置的应用。**原有资料、图标、Wine 版本和 Windows 客户端版本都会保留。**

<a id="独立版更新"></a>

### 独立安装版更新

从屏幕左上角选择 **「鹏实 e → 关于鹏实 e Mac」**，可以查看构建号、Windows 客户端版本、打包工具、Wine 版本和应用签名。旧版可从屏幕右上角的「鹏实 e」菜单进入。

「打包方式」一栏显示「独立安装版」或「自行打包版」。前者已包含 Windows 客户端和 Wine，后者由你用 P11 Packager 和官方 EXE 导出。

**从构建 17 或 18 自动升级时，应用会重启两次。** 第一次安装构建 19，更新小包的读取方式。第二次安装构建 20（1.2.4），加入菜单组件。请等登录窗口出现。若停在构建 19，可退出后重新打开，或使用 P11 Packager 1.2.4 直接更新。无需手动解压更新包。

- **Developer ID 签名版（构建 17 起）** 每次启动会在运行 Wine 前检查 [GitHub 独立安装版更新](https://github.com/Qianli-Ma/P11_for_mac/releases/tag/p11-standalone)。如有新构建，应用会下载与内置 Wine 匹配的小包和签名，验证更新包和重组后的整份应用，再自动原位替换并重启。无需重新下载 Wine 或 EXE。检查、下载或验签失败时会继续使用原版。构建 18 起可在「关于鹏实 e Mac」查看检查结果。
- **Developer ID 签名版（构建 15、16）** 先打开一次完成初始化，正常退出。按上面的步骤用 P11 Packager 1.2.4 或更高版本点一次「更新 APP」。确认提示中写有「从 GitHub 获取签名更新包」后再更新。完成后即可在启动时自动更新。
- **本机临时签名版** 仍用「更新 APP」在本机更新，保留原 Wine 和资料，使用本机临时签名。它不会自动安装 Developer ID 签名小包。

更新需要应用所在目录可写，请保留资料备份。Apple 公证仅覆盖正式发布的 P11 Packager。独立安装版的构建 19 和 20 使用 Developer ID 签名，未提交 Apple 公证。

## 常见问题

### 「导出 APP」或「更新 APP」是灰色的，怎么办？

| 「目标 APP」下的提示 | 处理方法 |
| --- | --- |
| 选择安装包 | 首次导出时，请选择 `.exe`。如果想更新已有应用，请检查所选文件夹里是否有 `鹏实 e.app`。 |
| 独立安装版将从 GitHub 获取签名更新包 | 确认已退出客户端后，点「更新 APP」。已是最新构建时不会重复安装。 |
| 此处已有 APP | 可以直接点「更新 APP」。如果想另装一份，请换一个文件夹导出。 |
| 已有同名项目 | 工具无法更新这个同名项目。如需另装一份，请换一个文件夹导出。 |
| 无法确认资料归属 | 将应用放回上次成功启动时的位置，恢复原名后重试。 |
| 找不到资料目录 | 请从备份恢复原目录。重新导出会创建独立的资料目录，无法找回旧资料。 |

### 需要自己安装 Wine 吗？

不需要。工具会根据 macOS 版本选择 MetalSharp Wine，下载时校验文件大小、SHA-256 和代码签名。之后会复用本机缓存。

- **macOS 15.0 至 26.3** 使用 Wine 10.0。
- **macOS 26.4 及以上** 默认使用 Wine 11.0，也可手动选择 Wine 10.0。

如果在 Parallels 中使用 Wine 11.0 时初始化失败，先选好导出文件夹，再改用 Wine 10.0。切换文件夹会重置默认选项。

### 客户端资料在哪里？

在 Finder 中按 `Shift + Command + G`，输入对应的目录路径。

- **自行打包版**　默认使用 `~/Library/Application Support/P11 Generator/`。其中 `Clients/` 保存客户端资料，`Wine/` 保存运行环境缓存。请保留这两个目录。
- **从旧版 P11 原位更新的应用**　沿用旧版的资料目录，通常是 `~/Library/Application Support/P11/`。
- **独立安装版**　Wine 10 和 11 分别使用 `~/Library/Application Support/org.p11.client.portable.wine10/` 和 `~/Library/Application Support/org.p11.client.portable.wine11/`。

## 版本与兼容性

<details>
<summary>更新日志（1.1.3 至 1.2.4）</summary>

| 版本 | 主要变化 |
| --- | --- |
| [1.2.4](https://github.com/Qianli-Ma/P11_for_mac/releases/tag/v1.2.4) | Wine 10 和 11 的左上角菜单均显示「鹏实 e」，「关于」中可查看打包方式。修复首次启动时登录窗和二维码过小的问题，加快独立安装版首次启动，改善后台闲置后的退出响应。支持含菜单组件的签名更新包。 |
| [1.2.3](https://github.com/Qianli-Ma/P11_for_mac/releases/tag/v1.2.3) | 支持 Wine 10 和 11 独立安装版原位更新。签名版从 GitHub 下载匹配的小包，保留 Developer ID 签名和资料。恢复「关于鹏实 e Mac」窗口。 |
| [1.2.2](https://github.com/Qianli-Ma/P11_for_mac/releases/tag/v1.2.2) | 启动时自动检查更新，更换导出文件夹时按系统版本重新选择 Wine。 |
| [1.2.1](https://github.com/Qianli-Ma/P11_for_mac/releases/tag/v1.2.1) | 支持 macOS 15 和两种 Wine 版本，聊天中的附件用 macOS 默认应用打开。 |
| 1.2.0 | 支持 Developer ID 签名、公证、发行包验签和更新后自动重启。 |
| 1.1.7 | 验证 3.4.0.2803 的导出、原位更新和缓存复用。 |
| 1.1.6 | 修复退出后 Dock 图标和 Wine 进程残留的问题。 |
| 1.1.5 | 修复 3.5.0.4411 内置文档白屏。 |
| 1.1.4 | 增加获取企业配置时的 HTTPS 重试次数。 |
| 1.1.3 | 验证隐藏、最小化和从 Dock 重新打开窗口。 |

</details>

<details>
<summary>已测试的 Windows 客户端版本与已知限制</summary>

以下是早期版本在 Mac mini（Apple M6，macOS 27.2.1）上的实测记录，尚未覆盖所有系统与客户端组合。

- **3.4.0.2803 x64** 已验证导出、原位更新和从 Finder 启动。一次测试在服务器设置阶段失败。另一次使用早期启动器登录后，客户端可自行更新到 3.5.0.4411 x64。
- **3.5.0.4411 x64** 已验证启动、窗口恢复、退出及聊天与内置文档之间的切换。获取企业配置时可能需要多次重试，曾在第五次请求后显示登录二维码。

独立安装版在 Parallels macOS 15.1 上验证了 Wine 10.0 构建 17 到 18 的启动检查、自动替换和重启，更新后签名有效、测试文档未变。Wine 11.0 需要 macOS 26.4 或更高版本。

对于匹配的 3.4.0.2803 安装包，工具使用经校验的 7-Zip 提取客户端、会议和文档组件。其他安装包可能需要手动完成安装。若无法从安装包或客户端提取图标，工具会说明原因并使用通用图标。

</details>

## 从源码构建

<details>
<summary>构建依赖、打包命令与发行签名</summary>

准备好含 macOS 26.5 或更高版本 SDK 的 Xcode 命令行工具、Homebrew 和 Python 3。编译 Wine 菜单组件需要新版 SDK，Packager 最低仍支持 macOS 15。在仓库根目录运行以下命令。

```sh
brew install mingw-w64 bison gettext
./package.sh
(cd dist && shasum -a 256 -c P11-Packager-macOS-arm64.zip.sha256)
```

首次构建会下载并校验两个版本的 Wine 源码和 llvm-mingw。修改 [附件打开补丁](scripts/attachment-open.patch) 或 [应用菜单补丁](scripts/client-menu.patch) 后，请先运行 `./scripts/build-attachment-shell.sh` 重新编译两版组件，再打包。

构建产物位于 `dist/`，包括 `P11 Packager.app`、`P11-Packager-macOS-arm64.zip` 和对应的 `.zip.sha256` 校验文件。

- **本地构建** 无需发行私钥。
- **工具自更新** 需要同一正式 Release 中的 ZIP 和同名 `.zip.sig` 签名文件。维护者可将发行私钥路径作为 `./package.sh` 的参数生成签名。自动发布步骤见 [发布工作流](.github/workflows/release.yml)。
- **配置文件** [Settings.plist](Resources/Settings.plist) 和 [Wine10.plist](Resources/Wine10.plist) 记录下载来源与校验值，[UpdatePublicKey.txt](Resources/UpdatePublicKey.txt) 保存发行公钥。

**生成独立安装版签名小包**　递增 `Resources/Info.plist` 的构建号，运行 `./package.sh`。为每个 Wine 版本分别指定原版应用和空输出目录，使用同一团队的 Developer ID 和匹配的发行私钥。

```sh
P11_SIGN_IDENTITY="$identity" scripts/build-standalone-update.sh "$old_app" "$output_dir" "$update_private_key"
```

脚本生成重签的完整应用和一对更新附件。菜单版小包使用 `P11-Menu-Wine10-b<构建号>.zip` 或 `P11-Menu-Wine11-b<构建号>.zip`，包含启动器、重启助手、公钥、应用信息、签名清单及三个窗口驱动文件。完整 Wine 引擎和 Windows 安装资源留在本机。

构建 18 及更早的独立安装版只解压五个文件。构建 19 过渡包使用 v1.2.3 的源码和五文件打包脚本，仅替换为 v1.2.4 的 `Sources/Updates/StandaloneUpdate.swift`，保留旧菜单。构建 20 使用八文件脚本。两种格式各自从同一份签名原件生成，不能共用同一 Wine 版本的构建号。

在 `p11-standalone` 预发布中保留旧附件。先上传各包的 `.zip.sig`，再上传菜单版 ZIP，最后上传过渡版 ZIP。这样旧客户端收到过渡版时就能继续获取菜单版。

</details>

## 许可

你可以为自己的非商业研究或评估使用和修改 P11 自有的代码、文档和素材。再分发原版或修改版须事先取得相应权利人的书面许可。用于学术发表时，请注明 P11 启动器及其贡献者。软件按现状提供，完整条款见 [LICENSE](LICENSE)。

Windows 客户端、Wine、7-Zip 及各自标识适用各自的许可条款。
