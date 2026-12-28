import AppKit

@MainActor
enum InstallPrompt {
    static func shouldOffer(_ source: URL, home: URL, skipped: Bool) -> Bool {
        guard !skipped, source.pathExtension == "app" else { return false }
        let path = source.standardizedFileURL.resolvingSymlinksInPath().path
        return !path.hasPrefix("/Applications/") &&
            !path.hasPrefix(home.appendingPathComponent("Applications").path + "/")
    }

    static func install(_ source: URL, in folder: URL) throws -> URL {
        let fm = FileManager.default
        let destination = folder.appendingPathComponent("P11 Packager.app")
        if fm.fileExists(atPath: destination.path) {
            throw CocoaError(.fileWriteFileExists)
        }
        // Stage on the destination volume so a failed copy never leaves a partial app.
        let temp = try fm.url(for: .itemReplacementDirectory, in: .userDomainMask,
                              appropriateFor: folder, create: true)
        defer { try? fm.removeItem(at: temp) }
        let copy = temp.appendingPathComponent(destination.lastPathComponent)
        try fm.copyItem(at: source, to: copy)
        try fm.moveItem(at: copy, to: destination)
        return destination
    }

    static func handleLaunch() -> Bool {
        let source = Bundle.main.bundleURL
        let key = "SkipPackagerInstallPrompt"
        guard shouldOffer(source, home: FileManager.default.homeDirectoryForCurrentUser,
                          skipped: UserDefaults.standard.bool(forKey: key)) else { return false }
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "将 P11 Packager 安装到“应用程序”吗？"
        alert.informativeText = "将复制到 /Applications 并重新打开。原文件会保留。从只读磁盘映像运行时无法自动更新。"
        alert.addButton(withTitle: "安装并打开")
        alert.addButton(withTitle: "继续使用当前位置")
        alert.addButton(withTitle: "退出")
        alert.showsSuppressionButton = true
        let response = alert.runModal()
        if response == .alertSecondButtonReturn {
            if alert.suppressionButton?.state == .on { UserDefaults.standard.set(true, forKey: key) }
            return false
        }
        guard response == .alertFirstButtonReturn else { NSApp.terminate(nil); return true }
        do {
            let destination = try install(source, in: URL(fileURLWithPath: "/Applications"))
            let config = NSWorkspace.OpenConfiguration()
            config.createsNewApplicationInstance = true
            NSWorkspace.shared.openApplication(at: destination, configuration: config) { app, error in
                DispatchQueue.main.async {
                    if app == nil {
                        let warning = NSAlert()
                        warning.messageText = "已安装，请从“应用程序”手动打开 P11 Packager。"
                        warning.informativeText = error?.localizedDescription ?? ""
                        warning.runModal()
                        NSWorkspace.shared.activateFileViewerSelecting([destination])
                    }
                    NSApp.terminate(nil)
                }
            }
            return true
        } catch {
            let warning = NSAlert()
            warning.messageText = "无法安装 P11 Packager"
            warning.informativeText = (error as? CocoaError)?.code == .fileWriteFileExists
                ? "“应用程序”中已存在同名项目，未覆盖。请在 Finder 中检查已有版本。"
                : error.localizedDescription + " 请在 Finder 中手动复制到“应用程序”。"
            warning.addButton(withTitle: "退出")
            warning.addButton(withTitle: "继续使用当前位置")
            if warning.runModal() == .alertSecondButtonReturn { return false }
            NSApp.terminate(nil)
            return true
        }
    }
}
