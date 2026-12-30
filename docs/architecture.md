# 引擎和打包结构

一个 Packager 提供三个 Wine 版本。选择引擎、原位更新和识别旧客户端由 [Runtime.swift](../Sources/Launcher/Runtime.swift) 与 [GeneratorCore](../Sources/GeneratorCore/) 负责。影响 Wine 兼容性的代码集中在 [Engines](../Engines/)。

## 公共实现

| 目录 | 职责 |
| --- | --- |
| [Attachments](../Engines/Shared/Attachments/) | 在 Wine 处理文件关联前识别聊天附件 |
| [Menu](../Engines/Shared/Menu/) | 把应用菜单交给启动器，安装与引擎匹配的窗口驱动 |
| [Display](../Engines/Shared/Display/) | 客户端多屏识别、Retina、键盘映射、文档窗口刷新和主窗口监视 |
| [Browser](../Engines/Shared/Browser/) | 客户端与浏览器版本匹配、兼容组件和图形参数 |
| [Network](../Engines/Shared/Network/) | 根据客户端版本和运行环境选择连接设置 |
| [Camera](../Engines/Shared/Camera/) | macOS 采集助手、进程通信、帧转换和签名权限 |

通用组件可以按条件启用。具体范围见[引擎兼容矩阵](compatibility.md)。

## 每个版本的构建边界

每版的 `Config.plist` 记录下载给用户的运行环境，`build.sh` 固定编译替换组件所用的 Wine 源码提交及压缩包 SHA-256。两者对应不同的下载文件。

1. [组件构建入口](../scripts/build-attachment-shell.sh) 准备一次工具链，在独立子 Shell 中依次加载 [Wine 10](../Engines/Wine10/build.sh)、[Wine 11](../Engines/Wine11/build.sh)、[Wine 17](../Engines/Wine17/build.sh) 的构建文件。
2. 每版调用 `build_shell`。校验并解压该版源码后，先应用附件与菜单补丁，再按参数顺序应用专属补丁。编译产物按版本命名，分别是 `shell32-<版本>.dll` 和 `winemac-<版本>.so`。
3. Wine 17 还在当前源码目录中构建 DNS、退出程序和 [DirectShow 适配层](../Engines/Wine17/Camera/)。[专属补丁](../Engines/Wine17/Patches/) 与源码版本配套。相机适配层依赖这版 Wine 的头文件、调用表及两种 Windows 架构的 DLL。
4. [打包入口](../build.sh) 编译启动器和原生组件，保留包内原有资源名并签名。[导出脚本](../scripts/copy-wine-layout) 依据导出客户端的 `Settings.plist` 安装对应引擎的组件。

三个版本的导出客户端复用同一套 `camera-17` 组件。两种架构的 `qcap.dll` 和 `qcap.so` 必须配套，`avicap32.dll` 由所选引擎提供。Wine 10、11 仍不安装 Wine 17 的 4 KB 页助手、DNS 和退出组件。导出目录包含相机组件不代表实际双向视频通话已通过验证。

## 应用包内的固定名称

| 仓库配置 | Packager 的 Resources | 导出客户端的 Resources |
| --- | --- | --- |
| [Wine 10](../Engines/Wine10/Config.plist) | `Wine10.plist` | `Settings.plist` |
| [Wine 11](../Engines/Wine11/Config.plist) | `Wine11.plist` | `Settings.plist` |
| [Wine 17](../Engines/Wine17/Config.plist) | `Settings.plist` | `Settings.plist` |

独立安装版小包按[既有文件清单](../Sources/Updates/StandaloneUpdate.swift)重组应用。源码目录变化不应改变资源名、可执行权限、签名顺序或小包内容。
