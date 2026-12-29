import AppKit
import Synchronization
import UniformTypeIdentifiers

@MainActor
final class GeneratorWindow: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private static let title = "P11 Packager"
    private static let appName = "鹏实 e.app"
    private static let applications = URL(fileURLWithPath: "/Applications", isDirectory: true)
    private static let folderPreference = "GeneratorTargetFolder"

    private enum TargetState {
        case empty
        case installed(WineEngine, signedUpdates: Bool)
        case unavailable(String)
    }

    private let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 570, height: 430),
                                  styleMask: [.titled, .closable, .miniaturizable],
                                  backing: .buffered, defer: false)
    private let directoryLabel = NSTextField(labelWithString: "")
    private let targetHint = NSTextField(wrappingLabelWithString: "")
    private let installerLabel = NSTextField(labelWithString: "将官方 EXE 安装包拖到这里")
    private let folderButton = NSButton(title: "选择文件夹…", target: nil, action: nil)
    private let installerButton = NSButton(title: "选择 EXE…", target: nil, action: nil)
    private let engineButton = NSPopUpButton(frame: .zero, pullsDown: false)
    private let exportButton = NSButton(title: "导出 APP", target: nil, action: nil)
    private let updateButton = NSButton(title: "更新 APP", target: nil, action: nil)
    private let checkButton = NSButton(title: "检查更新", target: nil, action: nil)
    private let finderButton = NSButton(title: "在 Finder 中显示", target: nil, action: nil)
    private let dropView = InstallerDropView()
    private let status = NSTextField(labelWithString: "等待操作")
    private let spinner = NSProgressIndicator()
    private let progressBar = NSProgressIndicator()
    private let percent = NSTextField(labelWithString: "")

    private var folder = applications
    private var installer: URL?
    private var targetState = TargetState.empty
    private var completedTarget: URL?
    private var busy = false
    private var checkingForUpdate = false
    private var pendingUpdate: LauncherRelease?
    private var target: URL { folder.appendingPathComponent(Self.appName, isDirectory: true) }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if InstallPrompt.handleLaunch() { return }
        let defaultState = inspect(target)
        if case .installed = defaultState {
            targetState = defaultState
        } else if let saved = UserDefaults.standard.string(forKey: Self.folderPreference), saved.hasPrefix("/") {
            folder = URL(fileURLWithPath: saved, isDirectory: true)
            targetState = inspect(target)
        } else {
            targetState = defaultState
        }

        configureWindow()
        refreshControls()
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
        lookupUpdate(automatically: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        busy ? .terminateCancel : .terminateNow
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool { !busy }

    func windowDidBecomeKey(_ notification: Notification) {
        guard !busy else { return }
        if case .installed = targetState { selectDefaultEngine() }
        targetState = inspect(target)
        refreshControls()
        presentPendingUpdate()
    }

    @objc private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.title = "选择目标文件夹"
        panel.prompt = "选择"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.directoryURL = folder
        panel.beginSheetModal(for: window) { [self] result in
            guard result == .OK, let selected = panel.url else { return }
            folder = selected.standardizedFileURL
            UserDefaults.standard.set(folder.path, forKey: Self.folderPreference)
            selectDefaultEngine()
            targetState = inspect(target)
            completedTarget = nil
            finish("已选择文件夹")
        }
    }

    @objc private func chooseInstaller() {
        let panel = NSOpenPanel()
        panel.title = "选择官方 Windows 安装包"
        panel.prompt = "选择"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.exe]
        panel.beginSheetModal(for: window) { [self] result in
            guard result == .OK, let selected = panel.url else { return }
            acceptInstaller(selected)
        }
    }

    private func acceptInstaller(_ url: URL) {
        guard !busy else { return }
        do {
            let file = url.resolvingSymlinksInPath()
            guard url.pathExtension.lowercased() == "exe",
                  try file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true,
                  FileManager.default.isReadableFile(atPath: file.path) else {
                throw ReleaseIssue("请选择一个可读取的官方 Windows EXE 安装包。")
            }
            installer = url
            finish("已选择安装包")
        } catch {
            finish("无法选择安装包", color: .systemRed)
            Task { await showError("无法选择安装包", reason: error.localizedDescription) }
        }
    }

    @objc private func exportApp() {
        guard !busy, case .empty = targetState, let installer else { return }
        let engine = WineEngine.exportChoices[engineButton.indexOfSelectedItem]
        runClientOperation("导出") { target, report in
            try await GeneratorCore.export(target: target, installer: installer, engine: engine, progress: report)
            return true
        }
    }

    @objc private func updateApp() {
        guard !busy, case .installed = targetState else { return }
        runClientOperation("更新") { target, report in
            try await GeneratorCore.update(target: target, progress: report)
        }
    }

    private func runClientOperation(_ action: String,
                                    work: @escaping (URL, @escaping @Sendable (String, Double?) -> Void) async throws -> Bool) {
        let destination = target
        let report = begin("正在\(action) APP")
        let completion = Mutex<String?>(nil)
        Task {
            let didInstall: Bool
            do {
                didInstall = try await work(destination) { message, fraction in
                    completion.withLock { $0 = fraction == 1 ? message : nil }
                    report(message, fraction)
                }
            } catch {
                targetState = inspect(destination)
                finish("\(action)失败", color: .systemRed)
                await showError("\(action) APP 失败", reason: error.localizedDescription)
                return
            }
            targetState = inspect(destination)
            // The core can include an icon fallback explanation in its final progress message.
            let summary = completion.withLock { $0 } ?? "\(action)完成"
            guard didInstall else { finish(summary); return }
            showStage("正在打开 APP", fraction: nil)
            do {
                _ = try await NSWorkspace.shared.openApplication(at: destination, configuration: .init())
                completedTarget = destination
                finish("\(summary) · 已自动打开", color: .systemGreen)
            } catch {
                completedTarget = destination
                finish("\(summary) · 无法自动打开", color: .systemOrange)
                await showError("无法打开「鹏实 e.app」", reason: error.localizedDescription, offerFinder: true)
            }
        }
    }

    @objc private func checkForUpdates() {
        lookupUpdate(automatically: false)
    }

    private func lookupUpdate(automatically: Bool) {
        guard !busy, !checkingForUpdate, pendingUpdate == nil else { return }
        checkingForUpdate = true
        checkButton.toolTip = nil
        refreshControls()
        Task {
            do {
                let result = try await ToolUpdate.lookup()
                checkingForUpdate = false
                refreshControls()
                switch result {
                case .current(let message):
                    if !automatically { setStatus(message) }
                case .available(let release):
                    pendingUpdate = release
                    presentPendingUpdate()
                }
            } catch {
                checkingForUpdate = false
                refreshControls()
                if automatically {
                    checkButton.toolTip = "自动检查更新失败：\(error.localizedDescription)"
                    return
                }
                setStatus("P11 Packager 更新失败", color: .systemRed)
                await showError("P11 Packager 更新失败", reason: error.localizedDescription)
            }
        }
    }

    private func presentPendingUpdate() {
        guard !busy, window.isVisible, !window.isMiniaturized, window.attachedSheet == nil, let release = pendingUpdate else { return }
        pendingUpdate = nil
        let report = begin("发现 P11 Packager 更新", clearResult: false)
        Task {
            do {
                if let result = try await ToolUpdate.install(release, from: window, progress: report) {
                    finish(result)
                } else {
                    finish("正在重新启动 P11 Packager")
                    NSApp.terminate(nil)
                }
            } catch {
                finish("P11 Packager 更新失败", color: .systemRed)
                await showError("P11 Packager 更新失败", reason: error.localizedDescription)
            }
        }
    }

    @objc private func revealInFinder() {
        guard let completedTarget else { return }
        NSWorkspace.shared.activateFileViewerSelecting([completedTarget])
    }

    private func inspect(_ target: URL) -> TargetState {
        do {
            let parent = target.deletingLastPathComponent()
            guard try parent.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true else {
                return .unavailable("目标位置不是文件夹。")
            }
            if let client = try GeneratorCore.installedClient(target: target) {
                return .installed(client.engine, signedUpdates: client.signedUpdates)
            }
            return .empty
        } catch {
            return .unavailable(error.localizedDescription)
        }
    }

    private func refreshControls() {
        directoryLabel.stringValue = folder.path
        directoryLabel.toolTip = folder.path
        installerLabel.stringValue = installer?.lastPathComponent ?? "将官方 EXE 安装包拖到这里"
        installerLabel.toolTip = installer?.path
        installerLabel.textColor = installer == nil ? .secondaryLabelColor : .labelColor
        exportButton.isEnabled = false
        updateButton.isEnabled = false
        window.defaultButtonCell = nil
        engineButton.isEnabled = false
        switch targetState {
        case .empty:
            engineButton.isEnabled = !busy && WineEngine.exportChoices.count > 1
            targetHint.stringValue = installer == nil
                ? "选择安装包后，将在此文件夹创建 APP。"
                : "安装包已就绪，可导出到此文件夹。"
            exportButton.isEnabled = !busy && installer != nil
            if exportButton.isEnabled { window.defaultButtonCell = exportButton.cell as? NSButtonCell }
        case .installed(let engine, let signedUpdates):
            engineButton.removeAllItems()
            engineButton.addItem(withTitle: "Wine \(engine.rawValue)")
            targetHint.stringValue = signedUpdates
                ? "独立安装版将从 GitHub 获取签名更新包，保留 Developer ID 签名、资料和 Wine 版本。"
                : "此处已有 APP，更新会保留资料和 Wine 版本，并使用本机临时签名。"
            updateButton.isEnabled = !busy
            if updateButton.isEnabled { window.defaultButtonCell = updateButton.cell as? NSButtonCell }
        case .unavailable(let reason):
            targetHint.stringValue = "请点「选择文件夹…」改选目标。\n\(reason)"
        }
        targetHint.toolTip = targetHint.stringValue
        folderButton.isEnabled = !busy
        installerButton.isEnabled = !busy
        dropView.acceptsInstaller = !busy
        checkButton.isEnabled = !busy && !checkingForUpdate && pendingUpdate == nil
        checkButton.title = checkingForUpdate ? "正在检查…" : "检查更新"
        finderButton.isHidden = completedTarget == nil || busy
        finderButton.toolTip = completedTarget?.path
        window.standardWindowButton(.closeButton)?.isEnabled = !busy
    }

    private func begin(_ message: String, clearResult: Bool = true) -> @Sendable (String, Double?) -> Void {
        if clearResult { completedTarget = nil }
        busy = true
        refreshControls()
        showStage(message, fraction: nil)
        return { [weak self] message, value in
            DispatchQueue.main.async {
                guard let self, self.busy else { return }
                self.showStage(message, fraction: value)
            }
        }
    }

    private func showStage(_ message: String, fraction: Double?) {
        setStatus(message)
        if let fraction {
            spinner.stopAnimation(nil)
            progressBar.isHidden = false
            progressBar.doubleValue = min(max(fraction, 0), 1)
            percent.stringValue = "\(Int((progressBar.doubleValue * 100).rounded()))%"
        } else {
            progressBar.isHidden = true
            percent.stringValue = ""
            spinner.startAnimation(nil)
        }
    }

    private func finish(_ message: String, color: NSColor = .labelColor) {
        busy = false
        spinner.stopAnimation(nil)
        progressBar.isHidden = true
        percent.stringValue = ""
        setStatus(message, color: color)
        refreshControls()
        presentPendingUpdate()
    }

    private func setStatus(_ message: String, color: NSColor = .labelColor) {
        status.stringValue = message
        status.toolTip = message
        status.textColor = color
    }

    private func showError(_ title: String, reason: String, offerFinder: Bool = false) async {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = title
        alert.informativeText = reason
        if offerFinder {
            alert.addButton(withTitle: "在 Finder 中显示")
            alert.addButton(withTitle: "关闭")
        } else {
            alert.addButton(withTitle: "好")
        }
        let response = await alert.beginSheetModal(for: window)
        if offerFinder && response == .alertFirstButtonReturn { revealInFinder() }
    }

    private func selectDefaultEngine() {
        engineButton.removeAllItems()
        engineButton.addItems(withTitles: WineEngine.exportChoices.map { "Wine " + $0.rawValue })
        engineButton.selectItem(at: 0)
    }

    private func configureWindow() {
        window.title = Self.title
        window.delegate = self
        window.isReleasedWhenClosed = false
        let menu = NSMenu()
        let appMenu = NSMenu()
        menu.addItem(withTitle: Self.title, action: nil, keyEquivalent: "").submenu = appMenu
        appMenu.addItem(withTitle: "退出 \(Self.title)", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        NSApp.mainMenu = menu
        for (button, action) in [(folderButton, #selector(chooseFolder)), (installerButton, #selector(chooseInstaller)),
                                 (exportButton, #selector(exportApp)), (updateButton, #selector(updateApp)),
                                 (checkButton, #selector(checkForUpdates)), (finderButton, #selector(revealInFinder))] {
            button.target = self
            button.action = action
        }

        let content = window.contentView!
        let targetTitle = NSTextField(labelWithString: Self.appName)
        targetTitle.font = .systemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
        directoryLabel.textColor = .secondaryLabelColor
        directoryLabel.lineBreakMode = .byTruncatingMiddle
        let locationDetails = NSStackView(views: [targetTitle, directoryLabel])
        locationDetails.orientation = .vertical
        locationDetails.alignment = .leading
        locationDetails.spacing = 2
        directoryLabel.widthAnchor.constraint(equalTo: locationDetails.widthAnchor).isActive = true
        let location = NSBox()
        location.boxType = .custom
        location.cornerRadius = 9
        location.borderColor = .separatorColor
        location.fillColor = .controlBackgroundColor
        location.contentViewMargins = .zero
        arrange(in: location.contentView!, symbol: "folder", details: locationDetails, button: folderButton)

        targetHint.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        targetHint.textColor = .secondaryLabelColor
        targetHint.maximumNumberOfLines = 3
        installerLabel.lineBreakMode = .byTruncatingMiddle
        arrange(in: dropView, symbol: "arrow.down.doc", details: installerLabel, button: installerButton)
        dropView.onDrop = { [weak self] in self?.acceptInstaller($0) }

        spinner.style = .spinning
        spinner.controlSize = .small
        spinner.isDisplayedWhenStopped = false
        spinner.setAccessibilityLabel("正在处理")
        progressBar.style = .bar
        progressBar.isIndeterminate = false
        progressBar.minValue = 0
        progressBar.maxValue = 1
        progressBar.isHidden = true
        progressBar.setAccessibilityLabel("操作进度")
        percent.font = .monospacedDigitSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
        percent.textColor = .secondaryLabelColor
        status.lineBreakMode = .byTruncatingTail
        status.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let statusRow = NSStackView(views: [spinner, status, NSView(), percent, finderButton])
        statusRow.spacing = 8
        selectDefaultEngine()
        engineButton.toolTip = "Wine 17.0 需要 macOS 27.0 或更新版本，Wine 11.0 需要 macOS 26.4 或更新版本。兼容模式可选 Wine 10.0。更新时保留原有 Wine 版本。"
        let actions = NSStackView(views: [engineButton, NSView(), updateButton, exportButton])
        actions.spacing = 10
        let separator = NSBox()
        separator.boxType = .separator
        let checkRow = NSStackView(views: [NSView(), checkButton])

        let targetHeading = heading("目标 APP")
        let installerHeading = heading("Windows 安装包")
        let layout = NSStackView(views: [targetHeading, location, targetHint, installerHeading, dropView,
                                         actions, separator, statusRow, progressBar])
        layout.orientation = .vertical
        layout.alignment = .leading
        layout.spacing = 8
        layout.setCustomSpacing(17, after: targetHint)
        layout.setCustomSpacing(17, after: dropView)
        layout.setCustomSpacing(14, after: actions)
        layout.setCustomSpacing(10, after: separator)
        layout.translatesAutoresizingMaskIntoConstraints = false
        checkRow.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(layout)
        content.addSubview(checkRow)
        NSLayoutConstraint.activate([
            layout.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 24),
            layout.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -24),
            layout.topAnchor.constraint(equalTo: content.topAnchor, constant: 22),
            checkRow.leadingAnchor.constraint(equalTo: layout.leadingAnchor),
            checkRow.trailingAnchor.constraint(equalTo: layout.trailingAnchor),
            checkRow.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -14),
            layout.bottomAnchor.constraint(lessThanOrEqualTo: checkRow.topAnchor, constant: -8),
            location.heightAnchor.constraint(equalToConstant: 65),
            dropView.heightAnchor.constraint(equalToConstant: 76),
            spinner.widthAnchor.constraint(equalToConstant: 16),
            spinner.heightAnchor.constraint(equalToConstant: 16)
        ] + [location, targetHint, dropView, actions, separator, statusRow, progressBar].map {
            $0.widthAnchor.constraint(equalTo: layout.widthAnchor)
        })
    }

    private func heading(_ title: String) -> NSTextField {
        let field = NSTextField(labelWithString: title)
        field.font = .systemFont(ofSize: 15, weight: .semibold)
        return field
    }

    private func arrange(in card: NSView, symbol: String, details: NSView, button: NSButton) {
        let icon = NSImageView()
        icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 21, weight: .regular))
        icon.contentTintColor = .secondaryLabelColor
        details.setContentHuggingPriority(.defaultLow, for: .horizontal)
        details.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        button.setContentHuggingPriority(.required, for: .horizontal)
        button.setContentCompressionResistancePriority(.required, for: .horizontal)
        for view in [icon, details, button] {
            view.translatesAutoresizingMaskIntoConstraints = false
            card.addSubview(view)
        }
        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
            icon.widthAnchor.constraint(equalToConstant: 23),
            icon.centerYAnchor.constraint(equalTo: card.centerYAnchor),
            details.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 12),
            details.trailingAnchor.constraint(equalTo: button.leadingAnchor, constant: -12),
            details.centerYAnchor.constraint(equalTo: card.centerYAnchor),
            button.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
            button.centerYAnchor.constraint(equalTo: card.centerYAnchor)
        ])
    }
}
