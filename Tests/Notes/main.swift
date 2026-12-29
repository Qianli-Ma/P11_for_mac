import Foundation

let sections = """
## 1.2.6（构建 22）

- 优化启动速度。
- 修复窗口显示。

## 1.2.5（构建 21）
- 新版安装前会提示。

- 附件说明，不属于更新日志。
"""
let next = StandaloneNotes.release(body: sections, build: 22)
precondition(next.version == "1.2.6")
precondition(next.lines == ["优化启动速度。", "修复窗口显示。"])
let earlier = StandaloneNotes.release(body: sections.replacingOccurrences(of: "\n", with: "\r\n"), build: 21)
precondition(earlier.version == "1.2.5")
precondition(earlier.lines == ["新版安装前会提示。"])

let legacy = """
用于鹏实 e 独立安装版自动更新。当前版本为 1.2.4（构建 20），新增「鹏实 e」应用菜单和「关于」中的打包方式，修复首次启动时二维码过小的问题，改善启动和退出速度。

- 构建 17 和 18 会先自动安装构建 19，再升级到构建 20。
"""
let old = StandaloneNotes.release(body: legacy, build: 20)
precondition(old.version == "1.2.4")
precondition(old.lines.count == 4 && old.lines[1].contains("二维码"))

let revised = """
这里的附件仅供已有的鹏实 e 独立安装版更新，无法单独安装。无需手动下载或解压。

Mac 启动器 1.2.4 新增左上角的「鹏实 e」菜单，可在「关于鹏实 e Mac」中查看打包方式。此版本修复了首次启动时登录窗口和二维码过小的问题，缩短了首次启动时间，也改善了后台闲置后退出缓慢的问题。
"""
let published = StandaloneNotes.release(body: revised, build: 20)
precondition(published.version == "1.2.4" && published.lines == old.lines)

func checkMissing(_ body: String?, build: Int) {
    let notes = StandaloneNotes.release(body: body, build: build)
    precondition(notes.version == nil && notes.lines == ["此构建未提供更新日志。"])
}
checkMissing(nil, build: 21)
checkMissing(legacy, build: 19)
checkMissing(sections, build: 2)
checkMissing(sections, build: 20)
checkMissing(sections + "\n## 1.2.7（构建 22）\n- 冲突", build: 22)
checkMissing("## 1.2（构建 21）\n- 版本无效", build: 21)
checkMissing("## 1.2.5（构建 21）\n\n## 1.2.6（构建 22）\n- 属于其他构建", build: 21)
checkMissing("## 1.2.5（构建 21）\n-    ", build: 21)

let installed = StandaloneNotes.installed(version: "1.2.5")
precondition(installed.version == "1.2.5" && installed.lines.joined().contains("默认"))
precondition(StandaloneNotes.installed(version: "9.9.9").lines == ["此版本未提供更新日志。"])
let history = StandaloneNotes.history(before: "1.2.4")
precondition(history.hasPrefix("1.2.3") && history.contains("1.2.2") && !history.contains("1.2.4"))
precondition(StandaloneNotes.history(before: "1.2.10").hasPrefix("1.2.5"))
precondition(StandaloneNotes.history(before: "1.2.2").isEmpty)
print("StandaloneNotes passed")
