# P11 Packager

P11 Packager 借助 Wine 在 Mac 上运行 Windows 版鹏实 e。只需在本机打包一次，以后直接从 Finder 打开 `鹏实 e.app` 即可。

**[下载最新版 P11 Packager（DMG）](https://github.com/Qianli-Ma/P11_for_mac/releases/latest/download/P11-Packager-macOS-arm64.dmg)** · [首次使用](#首次使用) · [更新已有应用](#原位更新已有应用) · [开发进度](#开发进度) · [常见问题](#常见问题) · [所有版本](https://github.com/Qianli-Ma/P11_for_mac/releases)

**[1.2.6 更新日志](docs/releases/1.2.6.md)** · 三版鹏实 e 均可从菜单栏图标唤回主窗，并在应用菜单或关于窗口反馈问题。修复多屏右键菜单错位，改善 Wine 10 和 11 的登录及内置浏览器体验。

使用 Wine 10 或 11 的用户如需视频通话，请在 macOS 27 或更高版本上用官方 EXE 在新文件夹导出 Wine 17 版并重新登录。「更新 APP」会保留原 Wine 和资料，新导出的应用不会自动迁移旧资料。

## 首次使用

- **系统要求**　搭载 Apple 芯片的 Mac，运行 macOS 15.0 或更高版本。
- **另需准备**　鹏实 e 官方 Windows 安装包（`.exe`）。下载的 DMG 仅包含打包工具。

1. 打开 DMG，将 `P11 Packager.app` 拖到「Applications」，然后从「应用程序」打开。若直接从磁盘映像或解压目录启动，请选择「安装并打开」。已有同名应用时不会覆盖。
2. 在 **「目标 APP」** 下确认保存位置。默认是「应用程序」，也可以点「选择文件夹…」改到其他可写位置。
3. 将 `.exe` 拖到 **「Windows 安装包」** 区域，或点「选择 EXE…」选取文件。
4. 保留默认的 Wine 版本，点 **「导出 APP」**。首次使用时会自动下载所选运行环境。Wine 17.0 约 1.63 GB，Wine 11.0 和 Wine 10.0 各约 1.40 GB。若弹出 Windows 安装窗口，请按提示完成安装。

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

> 1.2.6 发布的是打包工具。下述独立安装版新功能随对应的启动器生效。已发布的 Wine 10 和 11 签名小包仍为 1.2.4，升级工具不会改变它们。

从屏幕左上角选择 **「鹏实 e → 关于鹏实 e Mac」**，可以查看构建号、Windows 客户端版本、打包工具、Wine 版本和应用签名。旧版可从屏幕右上角的「鹏实 e」菜单进入。

「打包方式」一栏显示「独立安装版」或「自行打包版」。前者已包含 Windows 客户端和 Wine，后者由你用 P11 Packager 和官方 EXE 导出。

**从构建 17 或 18 自动升级时，应用会重启两次。** 第一次安装构建 19，更新小包的读取方式。第二次安装构建 20（1.2.4），加入菜单组件。请等登录窗口出现。若停在构建 19，可退出后重新打开，或使用 P11 Packager 1.2.4 直接更新。无需手动解压更新包。

- **Developer ID 签名版（1.2.5 起）** 每次启动会在运行 Wine 前检查 [GitHub 独立安装版更新](https://github.com/Qianli-Ma/P11_for_mac/releases/tag/p11-standalone)。发现新版本时先显示更新日志、Wine 版本和下载大小。点「稍后提醒」或在下载时取消，可继续使用原版。下次启动会重新检查。
- 点「安装并重新启动」后，应用会下载与当前 Wine 匹配的更新小包，核对更新签名和重组后的 Developer ID 签名，再原位替换并重启。无需重新下载 Wine 或 EXE。检查、下载或验签失败会保留当前版本。
- **「以后自动安装更新」默认不勾选**。可在更新弹窗中选择，也可在「关于鹏实 e Mac」中开启或关闭。每个 Wine 版本的设置分别保存。更新后首次启动显示本版日志。点「关于」中的「更新日志」可离线查看本版和历史版本，点「检查更新」可随时手动检查。
- **Developer ID 签名版（构建 17 至 20）** 仍按旧版规则自动替换并重启。升级到 1.2.5 的这一次由旧启动器执行，后续更新才会在安装前询问。
- **Developer ID 签名版（构建 15、16）** 先打开一次完成初始化，正常退出。按上面的步骤用 P11 Packager 1.2.4 或更高版本点一次「更新 APP」。确认提示中写有「从 GitHub 获取签名更新包」后再更新。完成后即可在启动时自动更新。
- **本机临时签名版** 仍用「更新 APP」在本机更新，保留原 Wine 和资料，使用本机临时签名。它不会自动安装 Developer ID 签名小包。

更新需要应用所在目录可写，请保留资料备份。Apple 公证仅覆盖正式发布的 P11 Packager。独立安装版的构建 19 和 20 使用 Developer ID 签名，未提交 Apple 公证。

## 开发进度

已划掉的项目已在主分支修复，可能尚未发布。查看[各版本更新日志](https://github.com/Qianli-Ma/P11_for_mac/releases)可确认你的版本包含哪些修复。

### 待解决

- [ ] `bug` 使用文档时，左上角菜单栏的应用名称在「鹏实 e」和「Wine」之间反复切换
- [ ] `bug` 切回鹏实 e 后，菜单栏仍显示其他应用的菜单
- [ ] `bug` 点击聊天主窗时，独立浏览器窗口也跟着回到前台
- [ ] `bug` 打开文档后，要等很久才能看到正文
- [ ] `bug` 拖动窗口时出现卡顿
- [ ] `bug` 使用多块屏幕时，新窗口没有在主窗口所在的屏幕上打开
- [ ] `bug` 在 App Exposé 中找不到鹏实 e 主窗口
- [ ] `bug` 调度中心把鹏实 e 显示为 Wine 的名称和图标
- [ ] `bug` 文档外围窗口横跨三块屏幕，下沿超出桌面
- [ ] `bug` Dock 中偶尔多出一个 Wine 图标
- [ ] `bug` 鼠标滚轮的滚动方向有时与 macOS 相反
- [ ] `bug` 点击「文件」后无法打开文件列表
- [ ] `feat` 为电话、会议和浏览器分别显示不同的图标

### 已解决

- [x] `bug` ~~菜单栏右侧重复显示鹏实 e 图标和文字，单击图标或从右键菜单选择「打开」无法唤回主窗~~
- [x] `bug` ~~浏览器中右击网页或标签时，菜单出现在另一块屏幕上~~
- [x] `bug` ~~使用多块屏幕时，关闭文档的确认框看不到或点不到~~
- [x] `bug` ~~正常退出时提示失败，客户端仍在后台运行~~
- [x] `bug` ~~登录后聊天主窗停在「接收中」约一分钟，期间无法操作~~

[反馈问题或提出功能建议](https://github.com/Qianli-Ma/P11_for_mac/issues/new?template=feedback.yml)时，如果清单里已有相同条目，请注明是哪一项。已划掉的问题再次出现时，请补充复现步骤。

## 常见问题

### 怎样发起语音和视频通话？

在 Wine 17 版鹏实 e 中打开一对一聊天，选择语音或视频通话。语音通话只需麦克风，无需开启摄像头。视频通话支持本地预览和双向音视频。首次使用时请按 macOS 提示允许访问麦克风或摄像头。若之前拒绝过，可在「系统设置 → 隐私与安全性」中的「麦克风」或「相机」里更改。

关闭视频或挂断后，应用会释放摄像头。目前仅支持 Mac 内置摄像头，画面为 640 × 480，宽画面会居中裁剪。正式版 1.2.5 导出的 Wine 10、11 客户端和已发布的独立安装版更新小包均未加入这项摄像头支持。1.2.6 为 Wine 10、11 导出时也会安装相机组件，双向视频通话仍待实测。

### 为什么登录后聊天窗口会卡约一分钟？

本机名解析和登录后的网络连接都可能耗时。Wine 17 初始化时优先从系统网卡读取本机地址。对匹配的 3.4.0.2803 自行打包版，工具会在 Wine 内减少默认的自动代理探测。若系统已开启自动代理发现或配置，或 Wine 内已有代理设置，则保留原配置。此操作不改变 macOS 网络设置，网络超时仍可能延迟登录。

### 退出时提示「鹏实 e 尚未退出」怎么办？

在 Wine 17 自行打包版里，只有聊天主窗打开时，选「退出鹏实 e」会先收起主窗，再结束会话。请等待 Dock 中的运行指示消失，无需重复点击。

如果弹出「鹏实 e 尚未退出」，说明 Wine 17 没有完成退出请求。若还有文档或确认窗口，先选「取消退出」，处理完再退出。若主窗口已经收起并且没有待处理的内容，可点「重试退出」。请等 Dock 中的运行指示消失再更新应用。

### 如何反馈问题？

1.2.6 导出的 Wine 10、11、17 自行打包版和独立安装版都可以从「鹏实 e → 反馈问题…」或「关于鹏实 e Mac → 反馈问题…」发起反馈。点「在 GitHub 上反馈…」后，浏览器会打开预填了打包方式和版本信息的草稿。请补充复现步骤、预期结果和实际结果，检查隐私信息后再提交。点「取消」不会打开浏览器。

从 1.2.5 起，客户端意外退出时也可点提示框中的「在 GitHub 上反馈…」打开反馈草稿。草稿会额外填写退出码或终止信号。点「好」只关闭提示框。

两种草稿都不会附带日志、本地路径或聊天内容。提交的 Issue 将公开。提交前请先查看[开发进度](#开发进度)。如果旧版没有反馈入口、窗口卡住或想提出功能建议，请直接填写 [GitHub 反馈表单](https://github.com/Qianli-Ma/P11_for_mac/issues/new?template=feedback.yml)。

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
- **macOS 26.4 至 26.x** 默认使用 Wine 11.0，可选 Wine 10.0。
- **macOS 27.0 及以上** 默认使用 [MetalSharp Wine 17.0](https://github.com/metalsharp/MetalSharp-Wine/releases/tag/v17.0)，也可选 Wine 11.0 或 10.0。

P11 Packager 1.2.5 使用的 [MetalSharp Wine 17 ARM64/FEX 版](https://github.com/metalsharp/MetalSharp-Wine/blob/v17.0/README.md) 要求 macOS 27 或更高版本。另有适用于 macOS 15 及以上的 x86_64 版，P11 尚未适配。

在 Parallels 中遇到初始化失败时，可先选好导出文件夹，再选择 Wine 10.0。更换文件夹会恢复默认选项。

**已有 Wine 10 或 11 应用** 可以继续原位更新。若需保留历史资料，请继续使用原应用。新导出的应用不会自动迁移旧资料。

### 客户端资料在哪里？

在 Finder 中按 `Shift + Command + G`，输入对应的目录路径。

- **自行打包版**　默认使用 `~/Library/Application Support/P11 Generator/`。其中 `Clients/` 保存客户端资料，`Wine/` 保存运行环境缓存。请保留这两个目录。
- **从旧版 P11 原位更新的应用**　沿用旧版的资料目录，通常是 `~/Library/Application Support/P11/`。
- **独立安装版**　已发布的 Wine 10 和 11 版本分别使用 `~/Library/Application Support/org.p11.client.portable.wine10` 和 `~/Library/Application Support/org.p11.client.portable.wine11`。

## 版本与兼容性

<details>
<summary>更新日志（1.1.3 至 1.2.6）</summary>

| 版本 | 主要变化 |
| --- | --- |
| [1.2.6](docs/releases/1.2.6.md) | 三版鹏实 e 均可从菜单栏图标唤回主窗，并在应用菜单或关于窗口反馈问题。修复多屏右键菜单错位，改善 Wine 10 和 11 的登录及内置浏览器体验。 |
| [1.2.5](docs/releases/1.2.5.md) | Wine 17 版支持一对一语音和视频通话、本地画面预览，挂断后释放摄像头。修复部分聊天链接白屏，缩短登录等待，减少退出重试。首次配置可查看进度，意外退出时可打开反馈草稿。 |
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

Wine 17 测试版在 macOS 27.4、鹏实 e 3.4.0.2803 x64 上验证了聊天、内置网页、附件通过文本编辑和预览打开、双向语音和视频。启动与退出修正后，连续十轮均进入聊天主窗并正常退出，主窗出现用时 16–20 秒。过往数据库线程的偶发退出码 5 尚未确认根因。多人会议未验证。

先前在 Parallels macOS 15.1 上验证了 Wine 10 导出和登录窗口显示，在 macOS 27.4 验证了 Wine 11 应用原位更新后保留原资料路径。

以下是早期版本在 Mac mini（Apple M6，macOS 27.2.1）上的实测记录，尚未覆盖所有系统与客户端组合。

- **3.4.0.2803 x64** 已验证导出、原位更新和从 Finder 启动。一次测试在服务器设置阶段失败。另一次使用早期启动器登录后，客户端可自行更新到 3.5.0.4411 x64。
- **3.5.0.4411 x64** 已验证启动、窗口恢复、退出及聊天与内置文档之间的切换。获取企业配置时可能需要多次重试，曾在第五次请求后显示登录二维码。

独立安装版在 Parallels macOS 15.1 上验证了 Wine 10.0 构建 17 到 18 的启动检查、自动替换和重启，更新后签名有效、测试文档未变。Wine 11.0 需要 macOS 26.4 或更高版本。

对于匹配的 3.4.0.2803 安装包，工具使用经校验的 7-Zip 提取客户端、会议和文档组件。其他安装包可能需要手动完成安装。若无法从安装包或客户端提取图标，工具会说明原因并使用通用图标。

</details>

## 从源码构建

[引擎目录和补丁归属](docs/architecture.md) · [适用版本](docs/compatibility.md) · [开发与验证](docs/development.md)

<details>
<summary>构建依赖、打包命令与发行签名</summary>

准备好含 macOS 26.5 或更高版本 SDK 的 Xcode 命令行工具、Homebrew 和 Python 3。编译 Wine 菜单组件需要新版 SDK，Packager 最低仍支持 macOS 15。在仓库根目录运行以下命令。

```sh
brew install mingw-w64 bison gettext
./package.sh
./Tests/Shared/Engines/check.sh
./Tests/Shared/Camera/check.sh
./Tests/Dialog/check-crash.sh
(cd dist && shasum -a 256 -c P11-Packager-macOS-arm64.{dmg,zip}.sha256)
```

首次构建会下载并校验 Wine 10、11、17 的源码和 llvm-mingw。三版共用[附件打开补丁](Engines/Shared/Attachments/attachment-open.patch)和[应用菜单补丁](Engines/Shared/Menu/client-menu.patch)。各版源码版本、校验值和专属补丁顺序分别由 [Wine 10](Engines/Wine10/build.sh)、[Wine 11](Engines/Wine11/build.sh) 和 [Wine 17](Engines/Wine17/build.sh) 的构建文件指定。需要完整重编时，在仓库根目录运行 `./scripts/build-attachment-shell.sh`。

Wine 17 把 [macOS 相机助手](Engines/Shared/Camera/)与 [DirectShow 适配层](Engines/Wine17/Camera/)及[停止通知补丁](Engines/Wine17/Patches/camera.patch)配套构建。按 Wine 17、10、11 顺序传入三个 `MetalSharp-Wine.app` 路径运行 `Tests/Shared/Camera/check.sh` 可额外验证导出目录和签名。此检查不会打开摄像头。

构建产物位于 `dist/`，包括 `P11 Packager.app`、`P11-Packager-macOS-arm64.dmg`、`P11-Packager-macOS-arm64.zip` 和对应的 `.sha256` 校验文件。

- **本地构建** 无需发行私钥。
- **工具自更新** 需要同一正式 Release 中的 ZIP 和同名 `.zip.sig` 签名文件。维护者可将发行私钥路径作为 `./package.sh` 的参数生成签名。自动发布步骤见 [发布工作流](.github/workflows/release.yml)。
- **配置文件** [Wine 10](Engines/Wine10/Config.plist)、[Wine 11](Engines/Wine11/Config.plist) 和 [Wine 17](Engines/Wine17/Config.plist) 各自的 `Config.plist` 记录运行环境的下载来源与校验值，[UpdatePublicKey.txt](Resources/UpdatePublicKey.txt) 保存发行公钥。

**生成独立安装版签名小包**　递增 `Resources/Info.plist` 的构建号，运行 `./package.sh`。为每个 Wine 版本分别指定原版应用和空输出目录，使用同一团队的 Developer ID 和匹配的发行私钥。

```sh
P11_SIGN_IDENTITY="$identity" scripts/build-standalone-update.sh "$old_app" "$output_dir" "$update_private_key"
```

脚本生成重签的完整应用和一对更新附件。菜单版小包按版本命名，如 `P11-Menu-Wine10-b<构建号>.zip`、`P11-Menu-Wine11-b<构建号>.zip`，包含启动器、重启助手、公钥、应用信息、签名清单及三个窗口驱动文件。完整 Wine 引擎和 Windows 安装资源留在本机。

构建 18 及更早的独立安装版只解压五个文件。构建 19 过渡包使用 v1.2.3 的源码和五文件打包脚本，仅替换为 v1.2.4 的 `Sources/Updates/StandaloneUpdate.swift`，保留旧菜单。构建 20 使用八文件脚本。两种格式各自从同一份签名原件生成，不能共用同一 Wine 版本的构建号。

每次发布 Packager 时，在 `docs/releases/<版本号>.md` 中填写更新日志。GitHub Actions 会将它用作 GitHub Release 正文，供客户端检查更新时显示。

发布独立安装版更新时，同步维护 `Sources/Launcher/StandaloneNotes.swift` 中的离线历史，并在 `p11-standalone` 的说明中按构建号分段。标题后连续的项目列表用于安装前预览，后面的通用说明需用空行隔开。多个 Wine 版本共用构建号时只写一段，示例如下。

```md
## 1.2.5（构建 21）

- 发现新版时，先显示更新日志和下载大小。
- 默认由你确认安装，也可以选择以后自动安装。
- 点「稍后提醒」可继续使用当前版本。
- 可在「关于鹏实 e Mac」中查看更新日志和历史版本。
- 客户端意外退出时，可从提示框打开 GitHub 反馈草稿。
```

在 `p11-standalone` 预发布中保留旧附件。先上传各包的 `.zip.sig`，再上传菜单版 ZIP，最后上传过渡版 ZIP。这样旧客户端收到过渡版时就能继续获取菜单版。

</details>

## 许可

你可以为自己的非商业研究或评估使用和修改 P11 自有的代码、文档和素材。再分发原版或修改版须事先取得相应权利人的书面许可。用于学术发表时，请注明 P11 启动器及其贡献者。软件按现状提供，完整条款见 [LICENSE](LICENSE)。

Windows 客户端、Wine、7-Zip 及各自标识适用各自的许可条款。
