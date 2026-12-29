import Foundation

struct StandaloneNotes {
    let version: String?
    let lines: [String]

    // The signed launcher carries the log so About also works offline.
    private static let log: [(version: String, lines: [String])] = [
        ("1.2.5", [
            "macOS 27 起，新导出默认使用 Wine 17，仍可选择 Wine 11 或 10。",
            "Wine 17 改善启动和退出，支持内置摄像头，修复部分聊天链接白屏。",
            "原位更新保留已有的 Wine 版本和资料。",
            "独立安装版发现新版时，先显示更新日志和下载大小。",
            "默认由你确认安装，也可以选择以后自动安装。",
            "点「稍后提醒」可继续使用当前版本。",
            "可在「关于鹏实 e Mac」中查看更新日志和历史版本。",
            "客户端意外退出时，可从提示框打开 GitHub 反馈草稿。"
        ]),
        ("1.2.4", [
            "新增「鹏实 e」菜单，可在「关于」中查看版本和签名。",
            "修复首次打开时登录二维码过小的问题。",
            "缩短首次启动的等待时间。",
            "在后台闲置一段时间后，退出应用更快。"
        ]),
        ("1.2.3", ["Wine 10 和 11 独立安装版支持原位更新，保留应用签名和个人资料。"]),
        ("1.2.2", ["打包工具启动时自动检查更新，并按 macOS 版本选择 Wine。"])
    ]

    static func installed(version: String) -> Self {
        guard let entry = log.first(where: { $0.version == version }) else {
            return Self(version: version, lines: ["此版本未提供更新日志。"])
        }
        return Self(version: version, lines: entry.lines)
    }

    static func history(before version: String) -> String {
        log.filter { $0.version.compare(version, options: .numeric) == .orderedAscending }
            .map { $0.version + "　" + $0.lines.joined() }
            .joined(separator: "\n\n")
    }

    static func release(body: String?, build: Int) -> Self {
        let missing = Self(version: nil, lines: ["此构建未提供更新日志。"])
        // Build 20 predates per-build headings. The release description has been edited since publication.
        guard let body else { return missing }
        if build == 20, !body.contains("## "), body.contains("1.2.4") {
            return installed(version: "1.2.4")
        }

        // Several patch builds share one GitHub release. Read only the selected build's list.
        let rows = body.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
        var result: Self?
        for (i, row) in rows.enumerated() {
            guard let heading = row.wholeMatch(of: #/## ([0-9]+\.[0-9]+\.[0-9]+)（构建 ([0-9]+)）/#),
                  heading.2 == String(build) else { continue }
            guard result == nil else { return missing }
            let lines = rows.dropFirst(i + 1).drop(while: { $0.isEmpty })
                .prefix(while: { $0.hasPrefix("- ") })
                .map { $0.dropFirst(2).trimmingCharacters(in: .whitespaces) }
            guard !lines.isEmpty else { return missing }
            result = Self(version: String(heading.1), lines: lines)
        }
        return result ?? missing
    }
}
