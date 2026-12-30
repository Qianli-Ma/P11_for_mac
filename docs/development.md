# 开发与验证

从 [架构说明](architecture.md) 找到实现位置，先核对[适用版本](compatibility.md)。提交、合并及发布遵循 [AGENTS.md](../AGENTS.md)。

## 放置修复

- 多个引擎使用相同实现时，在 `Engines/Shared/<功能>/` 维护一份。涉及哪些客户端和引擎，由调用位置明确选择。
- 单版补丁放在 `Engines/Wine<主版本>/Patches/`。在该版 `build.sh` 的 `build_shell` 调用中，把补丁路径依次列在源码提交和 SHA-256 后。目录里的文件不会自动应用。
- 依赖已配置 Wine 源码的额外组件在 `build_shell` 返回后构建。此时工作目录是该版源码根目录，`$engine` 指向版本目录，`$build` 指向仓库的构建目录。新增二进制时同步登记根目录 `build.sh` 的缓存依赖、签名和导出位置。

各版 `build.sh` 由 `scripts/build-attachment-shell.sh` 加载。完整构建命令见 [README](../README.md#从源码构建)。

## 分版验证

跨版本修复使用同一候选提交，分别记录实际引擎、系统、客户端、打包方式、修改前后表现和未验证项。涉及同一账号、摄像头或测试资料时逐个执行。

| 范围 | 入口和覆盖面 |
| --- | --- |
| 共用 | [引擎选择、启动与更新](../Tests/Shared/Engines/)、[浏览器组件](../Tests/Shared/Browser/)、[相机和导出布局](../Tests/Shared/Camera/) |
| Wine 10 | [最低系统与外接显示器](../Tests/Wine10/README.md) |
| Wine 11 | [系统选择与原位更新](../Tests/Wine11/README.md) |
| Wine 10、11、17 | [登录连接设置](../Tests/Shared/Network/check-network.sh)，传入对应引擎和 3.4.0.2803 导出客户端核对启动器 |
| Wine 10、11、17 | [多屏文档定位](../Tests/Shared/Display/check.sh)，传入正在运行的导出应用路径，需连接扩展屏 |
| Wine 17 | [首次退出](../Tests/Wine17/FirstQuit.md) |

浏览器检查按顺序传入导出的应用、3.4 和 3.5 两个原版 `WeChatAppEx.exe` 及 3.4.0.2803 的原版 `penglab.exe`。检查覆盖组件文件、首次和重复启动时的选择逻辑。文档是否可用需另外记录入口响应、正文首次可读时间、重复打开、滚动和关闭。

相机检查无参数时只检查帧转换，传入三版引擎才检查导出目录。双向通话需要独立实测。

多屏检查通过当前源码的客户端启动入口运行一个只读探针，比较加载 WineMetalGL 前后非主屏文档矩形对应的工作区。实机复验时，将多标签文档移到与主窗不同的屏幕，关闭整个文档窗，确认提示框在文档上方，取消后原标签仍可操作。再分别右击标签栏和正文，检查菜单是否跟随指针且可用 Esc 收起。
