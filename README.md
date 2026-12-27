# P11 Packager

P11 Packager 借助 Wine 在 Mac 上运行 Windows 版鹏实 e。你可以用它生成 `鹏实 e.app`，也可以更新已有应用的启动器。

**[下载最新版 P11 Packager（ZIP）](https://github.com/Qianli-Ma/P11_for_mac/releases/latest/download/P11-Packager-macOS-arm64.zip)** · [首次使用](#首次使用) · [更新已有应用](#如何更新) · [常见问题](#常见问题) · [所有版本](https://github.com/Qianli-Ma/P11_for_mac/releases)

## 首次使用

适用于 **Apple 芯片 Mac**，系统需为 **macOS 15.0 或更高版本**。Wine 11 需要 macOS 26.4 或更高版本。

- **已有独立安装版**　直接打开 `鹏实 e.app`，等待首次初始化完成。应用已包含 Windows 客户端和 Wine，无需打包。
- **自行打包**　下载上方 ZIP 并准备鹏实 e 官方 Windows 安装包（`.exe`）。ZIP 只包含打包工具。

### 首次导出

1. 解压 ZIP，打开 `P11 Packager.app`。
2. 在 **「目标 APP」** 下确认保存位置。默认是「应用程序」，也可点「选择文件夹…」更改。
3. 将 `.exe` 拖到 **「Windows 安装包」** 区域，或点「选择 EXE…」选取文件。
4. 保留默认的 Wine 版本，点 **「导出 APP」**。首次使用该版本时会下载约 1.4 GB 的运行环境。若出现 Windows 安装窗口，请按提示完成安装。

导出后会自动打开 `鹏实 e.app`。若未打开，点「在 Finder 中显示」，再双击应用。以后直接从 Finder 启动即可。

> [!IMPORTANT]
> **请勿移动或重命名自行打包的 `鹏实 e.app`。** 启动时会检查应用路径和资料目录。若已移动或改名，请放回原处并恢复原名。

## 如何更新

**升级 P11 Packager 不会自动更新已导出的 `鹏实 e.app`。** 更新 Mac 启动器时，原有资料、图标、打包方式、Wine 版本和 Windows 客户端版本都会保留。

| 想更新什么 | 操作 |
| --- | --- |
| 自行打包版（旧称「本机导出版」） | 退出鹏实 e，用 P11 Packager [手动更新](#原位更新已有应用)。 |
| 独立安装版（旧称「内置 Wine 独立版」） | 按[签名和构建号](#独立安装版更新)确认能否自动更新。 |
| P11 Packager 打包工具 | 启动时自动检查，也可点「检查更新」。有新版本时，点「安装并重新启动」。 |
| 鹏实 e Windows 客户端 | 在鹏实 e 中打开「设置 → 关于 → 检查更新」。 |

**查看版本**　在屏幕左上角选择「鹏实 e → 关于鹏实 e Mac」，查看打包方式、应用签名和构建号。旧版可从右上角的「鹏实 e」菜单进入。若没有「关于」选项，可[用打包工具查看更新提示](#原位更新已有应用)。

<a id="独立版更新"></a>

### 独立安装版更新

| 应用签名 | 构建号 | 更新方式 |
| --- | --- | --- |
| Developer ID | 17 及以上 | 启动时自动检查，有更新时自动安装并重启。 |
| Developer ID | 15、16 | 先打开一次，完成初始化后退出。用 P11 Packager [手动更新一次](#原位更新已有应用)，以后启动时会自动检查。 |
| 本机临时签名 | 全部 | 每次都用 P11 Packager [手动更新](#原位更新已有应用)，保留本机临时签名。 |

> [!NOTE]
> **从构建 17 或 18 自动升级到 1.2.4 时，鹏实 e 会重启两次。** 第一次安装过渡构建 19，第二次安装带新版菜单的构建 20。请等到登录窗口出现。如果停在构建 19，先退出再打开。仍未升级时，请用 P11 Packager 1.2.4 或更高版本[手动更新](#原位更新已有应用)。

[GitHub 上的独立安装版更新包](https://github.com/Qianli-Ma/P11_for_mac/releases/tag/p11-standalone)无法单独安装，无需手动下载或解压。

### 原位更新已有应用

要直接更新到带新版菜单的启动器，请用 **P11 Packager 1.2.4 或更高版本**，无需重新选择 `.exe`。请先备份[客户端资料](#客户端资料在哪里)，确认应用所在文件夹可写。

1. 从菜单栏选择 **「鹏实 e → 退出 鹏实 e」**。只关闭窗口时，资料可能仍在使用。
2. 在 P11 Packager 的「目标 APP」下确认**应用所在的文件夹**。若路径不对，点「选择文件夹…」更改。例如，`/Applications/鹏实 e.app` 对应「应用程序」。
3. 核对 Wine 版本和更新提示。Developer ID 签名的独立安装版应显示「从 GitHub 获取签名更新包」。自行打包版和临时签名的独立安装版会显示「使用本机临时签名」。
4. 点 **「更新 APP」**。安装成功后，工具会尝试重新打开应用。

## 常见问题

<details>
<summary>「导出 APP」或「更新 APP」是灰色的，怎么办？</summary>

| 「目标 APP」下的提示 | 处理方法 |
| --- | --- |
| 选择安装包 | 首次导出时选择 `.exe`。要更新已有应用，请确认所选文件夹里有 `鹏实 e.app`。 |
| 此处已有 APP | 退出鹏实 e 后点「更新 APP」。如需另装一份，请换一个文件夹导出。 |
| 已有同名项目 | 工具无法识别该项目。请保留原文件，另选文件夹导出。 |
| 无法确认资料归属 | 恢复原名和上次启动时的位置。旧版 P11 只有在工具能唯一确定原资料目录时才可更新。 |
| 缺少原有客户端或 Windows 资料 | 若独立安装版从未启动，请先打开一次，完成初始化后正常退出。若资料已丢失，请从备份恢复。 |
| 找不到资料目录 | 从备份恢复原目录。重新导出会创建新目录，无法找回旧资料。 |

</details>

<details>
<summary>独立安装版为什么没有自动更新？</summary>

请核对[应用签名和构建号](#独立安装版更新)，并确认应用所在目录可写。构建 18 起可在「关于鹏实 e Mac」查看检查结果。

- 检查、下载或验签失败时，应用会继续运行原版本。退出后重新打开即可重试，也可用 P11 Packager 手动更新。
- 如果工具提示「独立安装版暂无可用的签名更新」，本次不会重复安装或重启。

</details>

<details>
<summary>独立安装版更新时会下载哪些文件？是否经过 Apple 公证？</summary>

Developer ID 签名的独立安装版在启动 Wine 前检查更新。应用只下载与内置 Wine 匹配的更新包和签名，验证更新包及重组后的完整应用，再原位替换并重启。无需重新下载 Wine 或 Windows 安装包。

正式发布的 P11 Packager 已通过 Apple 公证。通过签名更新包安装的独立安装版（构建 19 和 20）带有 Developer ID 签名，未提交 Apple 公证。

</details>

<details>
<summary>需要自己安装 Wine 吗？如何选择版本？</summary>

独立安装版已包含 Wine。自行打包时，工具会自动下载 MetalSharp Wine，校验文件大小、SHA-256 和代码签名，之后复用本机缓存。

- **macOS 15.0 至 26.3** 使用 Wine 10.0。
- **macOS 26.4 及以上** 默认使用 Wine 11.0，也可手动选择 Wine 10.0。

如果在 Parallels 中使用 Wine 11.0 时初始化失败，先选好导出文件夹，再改用 Wine 10.0。切换文件夹会重置默认选项。

</details>

### 客户端资料在哪里？

在 Finder 中按 `Shift + Command + G`，输入 `~/Library/Application Support/`，再打开对应文件夹。

| 应用 | 默认资料目录 |
| --- | --- |
| 自行打包版 | `P11 Generator/Clients/`。请同时保留运行环境缓存 `P11 Generator/Wine/`。 |
| 从旧版 P11 原位更新的应用 | 沿用原目录，通常是 `P11/`。 |
| 独立安装版 · Wine 10 | `org.p11.client.portable.wine10/` |
| 独立安装版 · Wine 11 | `org.p11.client.portable.wine11/` |

## 版本与兼容性

<details>
<summary>更新日志（1.1.3 至 1.2.4）</summary>

| 版本 | 主要变化 |
| --- | --- |
| [1.2.4](https://github.com/Qianli-Ma/P11_for_mac/releases/tag/v1.2.4) | Wine 10 和 11 均支持「鹏实 e」菜单和新版签名更新包。「关于」显示打包方式。修复首次启动时登录窗口和二维码过小的问题，加快独立安装版首次启动和后台闲置后的退出。 |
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

**Mac mini（Apple M6，macOS 27.2.1）** 上的早期测试覆盖以下两个 Windows 客户端版本。

- **3.4.0.2803 x64** 已验证导出、原位更新和从 Finder 启动。一次测试在服务器设置阶段失败。另一次使用早期启动器登录后，客户端可自行更新到 3.5.0.4411 x64。
- **3.5.0.4411 x64** 已验证启动、窗口恢复、退出及聊天与内置文档之间的切换。获取企业配置时可能需要多次重试，曾在第五次请求后显示登录二维码。

**Parallels（macOS 15.1）** 上的独立安装版测试覆盖了 Wine 10.0 从构建 17 到 18 的启动检查、自动替换和重启。更新后签名有效，测试文档未变。以上测试尚未覆盖全部系统和客户端组合。

对于匹配的 3.4.0.2803 安装包，工具使用经校验的 7-Zip 提取客户端、会议和文档组件。其他安装包可能需要手动完成安装。若无法从安装包或客户端提取图标，工具会说明原因并使用通用图标。

</details>

## 从源码构建

<details>
<summary>本地构建 P11 Packager</summary>

准备 Xcode 命令行工具、Homebrew 和 Python 3。本地构建无需发行私钥。编译 Wine 菜单组件需要 **macOS SDK 26.5 或更高版本**，可用 `xcrun --sdk macosx --show-sdk-version` 检查。生成的打包工具仍支持 macOS 15.0 及以上版本。

在仓库根目录运行以下命令，完成打包并校验 ZIP。

```sh
brew install mingw-w64 bison gettext
./package.sh
(cd dist && shasum -a 256 -c P11-Packager-macOS-arm64.zip.sha256)
```

构建产物在 `dist/` 下，包括 `P11 Packager.app`、`P11-Packager-macOS-arm64.zip` 和对应的 `.zip.sha256` 校验文件。

首次构建会下载并校验两个版本的 Wine 源码和 llvm-mingw。修改[应用菜单补丁](scripts/client-menu.patch)后，构建脚本会根据文件时间重新编译。修改[附件打开补丁](scripts/attachment-open.patch)后，请先运行 `./scripts/build-attachment-shell.sh`，再运行 `./package.sh`。

[Settings.plist](Resources/Settings.plist) 和 [Wine10.plist](Resources/Wine10.plist) 记录下载来源与校验值，[UpdatePublicKey.txt](Resources/UpdatePublicKey.txt) 保存发行公钥。

</details>

<details>
<summary>维护者指南 · 发布打包工具和独立安装版更新包</summary>

**P11 Packager 正式版**

工具自更新需要同一正式 Release 中的 `P11-Packager-macOS-arm64.zip` 和 `P11-Packager-macOS-arm64.zip.sig`。本地生成签名时，将发行私钥路径作为 `./package.sh` 的参数。Developer ID 签名、Apple 公证和正式发布的完整步骤见[发布工作流](.github/workflows/release.yml)。

**独立安装版更新包**

1. 递增 [Info.plist](Resources/Info.plist) 中的 `CFBundleVersion`，运行 `./package.sh`。
2. 分别为 Wine 10 和 Wine 11 准备对应的已签名原版应用和独立的空输出目录。Developer ID 须与原应用属于同一团队，发行私钥须与公钥匹配。
3. 为每个 Wine 版本各运行一次[更新包脚本](scripts/build-standalone-update.sh)。

```sh
P11_SIGN_IDENTITY="$identity" scripts/build-standalone-update.sh \
  "$old_app" "$output_dir" "$update_private_key"
```

脚本生成重新签名的完整应用、更新 ZIP 和对应的 `.zip.sig`。更新 ZIP 仅包含启动器、重启助手、公钥、应用信息、签名清单和三个窗口驱动文件。完整 Wine 引擎和 Windows 安装资源留在本机。

**1.2.4 的过渡包与菜单版更新包**

构建 17 和 18 的更新器只识别旧文件名，且只解压五个文件。过渡包先升级更新器，让它能识别包含八个文件的菜单版更新包。

| 构建 | 文件名示例（Wine 10） | 生成方式 |
| --- | --- | --- |
| 19（过渡包） | `P11-Wine10-b19.zip` | 使用 v1.2.3 源码和原打包脚本，仅将 `Sources/Updates/StandaloneUpdate.swift` 替换为 v1.2.4 版本，保留旧菜单。 |
| 20（菜单版） | `P11-Menu-Wine10-b20.zip` | 使用 v1.2.4 的更新包脚本，加入菜单驱动。 |

Wine 11 的文件名将 `Wine10` 换为 `Wine11`。同一 Wine 版本的两种包要从同一份签名原件分别生成，构建号不能重复。

保留 [p11-standalone 预发布](https://github.com/Qianli-Ma/P11_for_mac/releases/tag/p11-standalone)中的旧附件。先上传所有 `.zip.sig`，再上传菜单版 ZIP，最后上传过渡包 ZIP。这样旧客户端在安装过渡包后就能继续获取菜单版。

</details>

## 许可

你可以为自己的非商业研究或评估使用和修改 P11 自有的代码、文档和素材。再分发原版或修改版须事先取得相应权利人的书面许可。用于学术发表时，请注明 P11 启动器及其贡献者。软件按现状提供，完整条款见 [LICENSE](LICENSE)。

Windows 客户端、Wine、7-Zip 及各自标识适用各自的许可条款。
