import AppKit

// The two Wine editions have separate data directories, even when both are installed.
struct StandalonePreferences: Codable {
    var automatic = false
    var lastSeenBuild: String?

    static func read(at root: URL) throws -> Self {
        let url = root.appendingPathComponent("MacUpdates.plist")
        do { return try PropertyListDecoder().decode(Self.self, from: Data(contentsOf: url)) }
        catch CocoaError.fileReadNoSuchFile { return Self() }
    }

    func save(at root: URL) throws {
        try PropertyListEncoder().encode(self).write(to: root.appendingPathComponent("MacUpdates.plist"), options: .atomic)
    }
}

@MainActor
struct StandaloneUpdater {
    enum Result {
        case restart
        case continuing(String)
    }

    let runtime: Runtime
    private let current: String
    private let build: String
    private var engine: String { "Wine " + runtime.engine.rawValue }

    init(_ runtime: Runtime) throws {
        guard let current = runtime.bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
              let build = runtime.bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String else {
            throw ReleaseIssue("找不到当前独立安装版的版本信息。")
        }
        self.runtime = runtime
        self.current = current
        self.build = build
    }

    func showNotes(updated: Bool) {
        let notes = StandaloneNotes.installed(version: current)
        StandaloneDialog(current: current, target: current, engine: engine, size: nil,
                         notes: notes.lines, history: StandaloneNotes.history(before: current))
            .showNotes(updated: updated)
    }

    // Existing 1.2.4 installations have a client but no saved update preferences.
    func atLaunch(hasClient: Bool) async throws -> Result {
        var preferences = try StandalonePreferences.read(at: runtime.root)
        if preferences.lastSeenBuild != build {
            if hasClient || preferences.lastSeenBuild != nil { showNotes(updated: true) }
            preferences.lastSeenBuild = build
            try preferences.save(at: runtime.root)
        }
        return try await check(preferences: preferences, manual: false) {}
    }

    func check(preferences: StandalonePreferences, manual: Bool,
               beforeInstall: () async throws -> Void) async throws -> Result {
        guard let patch = try await StandaloneUpdate.lookup(runtime: runtime, source: runtime.bundle) else {
            NSLog("P11 独立安装版 Wine %@ 已检查，无新构建", runtime.engine.rawValue)
            return .continuing("已检查 GitHub，暂无新版本。")
        }
        let notes = StandaloneNotes.release(body: patch.releaseBody, build: patch.build)
        let target = notes.version ?? "构建 \(patch.build)"
        let dialog = StandaloneDialog(current: current, target: target, engine: engine, size: patch.size,
                                      notes: notes.lines, history: StandaloneNotes.history(before: notes.version ?? current))
        dialog.automatic = preferences.automatic
        if manual || !preferences.automatic {
            let confirmed = dialog.confirm()
            // Revoking consent takes effect even if the user postpones this update.
            if preferences.automatic && !dialog.automatic {
                var changed = preferences
                changed.automatic = false
                try changed.save(at: runtime.root)
            }
            guard confirmed else { return .continuing("已推迟更新至 \(target)，下次启动时再检查。") }
        }
        do {
            return try await install(patch, dialog: dialog, preferences: preferences, beforeInstall: beforeInstall)
        } catch {
            // A manual check already reports errors. Startup normally logs network errors quietly.
            if !manual && !preferences.automatic {
                let alert = NSAlert()
                alert.messageText = "更新未完成，将继续使用当前版本"
                alert.informativeText = error.localizedDescription
                alert.runModal()
            }
            throw error
        }
    }

    private func install(_ patch: StandaloneUpdate, dialog: StandaloneDialog, preferences: StandalonePreferences,
                         beforeInstall: () async throws -> Void) async throws -> Result {
        let installed = runtime.bundle.bundleURL.resolvingSymlinksInPath()
        let root = try ReleaseInstall.stagingDirectory(beside: installed)
        var handedOff = false
        defer {
            dialog.close()
            if !handedOff { ReleaseInstall.clean(root) }
        }
        let meter = UpdateDownload { fraction in
            Task { @MainActor in dialog.progress(fraction) }
        }
        let download = Task {
            try await patch.stage(runtime: runtime, source: runtime.bundle, in: root, meter: meter) {
                dialog.status("正在验证更新包签名和应用完整性…")
            }
        }
        dialog.beginDownload { download.cancel() }
        let staged: URL
        do { staged = try await download.value }
        catch {
            if download.isCancelled && (error is CancellationError || (error as? URLError)?.code == .cancelled) {
                return .continuing("已取消下载，继续使用 \(current)。")
            }
            throw error
        }
        if !preferences.automatic && dialog.automatic {
            var changed = preferences
            changed.automatic = true
            try changed.save(at: runtime.root)
        }
        dialog.status("正在准备安装并重新启动鹏实 e…")
        try await beforeInstall()
        try await Task.detached { [runtime] in
            if FileManager.default.fileExists(atPath: runtime.prefix.path),
               try !runtime.waitForWineExit(timeout: .seconds(1)) {
                throw ReleaseIssue("原 Wine 会话仍在运行，请退出后再试。")
            }
            try ReleaseInstall.install(staged: staged, installed: installed, root: root)
        }.value
        handedOff = true
        NSLog("P11 独立安装版已验证构建 %d，准备替换并重启", patch.build)
        return .restart
    }
}
