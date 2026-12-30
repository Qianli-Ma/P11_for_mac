import AppKit
import UniformTypeIdentifiers

@MainActor
final class Launcher: NSObject, NSApplicationDelegate {
    private let generated = Bundle.main.bundleIdentifier?.hasPrefix(AppBinding.identifierPrefix) == true
    private var dataLock: ClientDataLock?
    private var workActivity: NSObjectProtocol?
    private var appName: String { generated ? "鹏实 e" : "P11" }
    private lazy var window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 500, height: 250),
                                  styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
    private let badge = NSImageView()
    private let status = NSTextField(wrappingLabelWithString: "")
    private let progress = NSProgressIndicator()
    private let select = NSButton(title: "选择 Windows 安装包…", target: nil, action: nil)
    private let openClient = NSButton(title: "打开客户端", target: nil, action: nil)
    private let cancelInstall = NSButton(title: "取消安装", target: nil, action: nil)
    private var cancelWork: (() -> Void)?
    private let update = NSButton(title: "检查启动器更新…", target: nil, action: nil)
    private var runtime: Runtime?
    private var client: URL?
    private var statusItem: NSStatusItem?
    private var updateStatus: String?
    private var menuClient: NSRunningApplication?
    private var process: Process? {
        didSet {
            updateActivity()
            if process != nil && statusItem == nil {
                let item = NSStatusBar.system.statusItem(withLength: generated ? NSStatusItem.squareLength : NSStatusItem.variableLength)
                if generated {
                    let button = item.button!
                    button.image = trayImage(NSApp.applicationIconImage)
                    button.toolTip = appName
                    button.setAccessibilityLabel(appName)
                    button.target = self
                    button.action = #selector(trayClicked(_:))
                    button.sendAction(on: [.leftMouseUp, .rightMouseUp])
                } else {
                    NSApp.setActivationPolicy(.accessory)
                    item.button?.title = appName
                    item.menu = statusMenu()
                }
                statusItem = item
            } else if process == nil, let item = statusItem {
                NSStatusBar.system.removeStatusItem(item)
                statusItem = nil
                if !generated && !quitting && !clientQuitRequested {
                    NSApp.setActivationPolicy(.regular)
                }
            }
        }
    }
    private var watcher: Process?
    private var hideConfirmation: DispatchWorkItem?
    private var hiddenWindow: (pid: UInt32, handle: UInt64)? {
        didSet { hideConfirmation?.cancel() }
    }
    private var busy = false
    private var quitting = false
    private var clientQuitRequested = false
    private var shutdownIncomplete = false
    private var iconError: String?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let notifications = NSWorkspace.shared.notificationCenter
        if generated {
            DistributedNotificationCenter.default().addObserver(
                self, selector: #selector(trayImageChanged(_:)), name: .init("org.p11.client.tray-image"),
                object: String(getpid()), suspensionBehavior: .deliverImmediately)
        }
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(requestMenu(_:)), name: .init("org.p11.client.request-menu"),
            object: String(getpid()), suspensionBehavior: .deliverImmediately)
        notifications.addObserver(self, selector: #selector(clientDidHide(_:)),
                                  name: NSWorkspace.didHideApplicationNotification, object: nil)
        for name in [NSWorkspace.didUnhideApplicationNotification, NSWorkspace.didActivateApplicationNotification] {
            notifications.addObserver(self, selector: #selector(clientActivated(_:)), name: name, object: nil)
        }
        if !generated { configureLauncherWindow() }
        let menu = NSMenu()
        let appMenu = NSMenu()
        let menuRoot = menu.addItem(withTitle: appName, action: nil, keyEquivalent: "")
        menuRoot.submenu = appMenu
        addClientItems(to: appMenu, shortcut: generated ? "" : ",")
        if !generated {
            appMenu.addItem(withTitle: "使用已安装客户端图标", action: #selector(useClientIcon), keyEquivalent: "").target = self
        }
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "退出 " + appName, action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        NSApp.mainMenu = menu
        setBusy(false)
        do {
            let runtime: Runtime
            if let id = Bundle.main.bundleIdentifier, WineEngine.portableEngine(for: id) != nil {
                let root = try Runtime.storageDirectory(named: id)
                try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true,
                                                        attributes: [.posixPermissions: 0o700])
                dataLock = try ClientDataLock(root)
                runtime = try Runtime(bundle: .main, root: root, cacheRoot: root)
            } else if generated {
                let binding = try AppBinding.read(from: .main)
                dataLock = try ClientDataLock(binding.data)
                runtime = try binding.runtime(bundle: .main)
            } else {
                runtime = try Runtime()
            }
            self.runtime = runtime
            client = try runtime.recordedClient()
            let standalone = WineEngine.portableEngine(for: runtime.bundle.bundleIdentifier) != nil
            if !standalone || client != nil {
                do { try ClientIcon.restore(cache: runtime.root) }
                catch { iconError = error.localizedDescription }
            }
            if standalone {
                setBusy(true)
                Task { await startStandalone(runtime) }
            } else if !generated, let installer = try ReleaseInstall.selectedInstaller(in: CommandLine.arguments) {
                startInstall(installer, runtime: runtime)
            } else if client != nil { open() }
            else if generated {
                throw LauncherFailure("找不到原有客户端。请恢复原资料目录，或使用 P11 Packager 重新导出。")
            }
            else { finish("选择本机 Windows 安装包以开始安装。") }
        } catch {
            reportFailure(error.localizedDescription)
            if generated { NSApp.terminate(nil) }
        }
    }

    // Check once while holding the data lock, before starting any Wine processes.
    private func startStandalone(_ runtime: Runtime) async {
        do {
            if try !StandaloneUpdate.isLocallySigned(at: runtime.bundle.bundleURL) {
                updateStatus = "正在检查独立安装版更新"
                switch try await StandaloneUpdater(runtime).atLaunch(hasClient: client != nil) {
                case .continuing(let message): updateStatus = message
                case .restart:
                    setBusy(false)
                    NSApp.terminate(nil)
                    return
                }
            }
        } catch {
            let message = "独立安装版自动更新失败，继续使用当前版本。\(error.localizedDescription)"
            updateStatus = message
            NSLog("%@", message)
        }
        setBusy(false)
        if client != nil { open(); return }
        guard let archive = runtime.bundle.url(forResource: "PengLab", withExtension: "tar") else {
            reportFailure("缺少客户端程序。")
            NSApp.terminate(nil)
            return
        }
        guard !FileManager.default.fileExists(atPath: runtime.prefix.path) else {
            reportFailure("初始化未完成，请检查资料目录：\(runtime.root.path)")
            NSApp.terminate(nil)
            return
        }
        startInstall(archive, runtime: runtime)
    }

    private func trayImage(_ image: NSImage) -> NSImage {
        let icon = image.copy() as! NSImage
        icon.size = NSSize(width: 18, height: 18)
        return icon
    }

    @objc private func trayImageChanged(_ note: Notification) {
        guard let button = statusItem?.button else { return }
        if note.userInfo == nil {
            button.image = trayImage(NSApp.applicationIconImage)
            return
        }
        guard let data = note.userInfo?["icon"] as? Data, let image = NSImage(data: data) else {
            NSLog("无法读取鹏实 e 托盘图标")
            return
        }
        button.image = trayImage(image)
    }

    @objc private func trayClicked(_ button: NSStatusBarButton) {
        if let event = NSApp.currentEvent, event.type == .rightMouseUp || event.modifierFlags.contains(.control) {
            NSMenu.popUpContextMenu(statusMenu(), with: event, for: button)
        } else {
            reopenFromTray()
        }
    }

    @objc private func reopenFromTray() {
        guard !busy, !quitting, NSApp.modalWindow == nil else { return }
        // A status item click can leave the launcher inactive. Use the same reopen event as the Dock.
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.allowsRunningApplicationSubstitution = false
        Task {
            do {
                _ = try await NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration)
            } catch {
                reportFailure("无法从菜单栏打开鹏实 e。\n\(error.localizedDescription)")
            }
        }
    }

    private func statusMenu() -> NSMenu {
        let menu = NSMenu()
        addClientItems(to: menu, shortcut: "", openAction: #selector(reopenFromTray))
        if !generated {
            menu.addItem(withTitle: "检查启动器更新…", action: #selector(checkUpdate), keyEquivalent: "").target = self
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: "退出 " + appName, action: #selector(NSApplication.terminate(_:)), keyEquivalent: "").target = NSApp
        return menu
    }

    private func addClientItems(to menu: NSMenu, shortcut: String, openAction: Selector = #selector(open)) {
        if generated {
            menu.addItem(withTitle: "关于鹏实 e Mac", action: #selector(showAbout), keyEquivalent: "").target = self
            menu.addItem(withTitle: "反馈问题…", action: #selector(sendFeedback), keyEquivalent: "").target = self
            menu.addItem(.separator())
        }
        let title = generated ? "打开 " + appName : "启动器窗口"
        let action = generated ? openAction : #selector(showWindow)
        menu.addItem(withTitle: title, action: action, keyEquivalent: shortcut).target = self
    }

    @objc private func sendFeedback() {
        guard let runtime, !busy, !quitting, NSApp.modalWindow == nil else { return }
        reportFeedback(.problem, runtime: runtime, client: client)
    }

    @objc private func showAbout() {
        guard let runtime, !busy, !quitting, NSApp.modalWindow == nil else { return }
        let alert = ClientAbout.alert(runtime: runtime, client: client, updateStatus: updateStatus)
        NSApp.activate()
        guard WineEngine.portableEngine(for: runtime.bundle.bundleIdentifier) != nil else {
            _ = ClientAbout.run(alert, onFeedback: sendFeedback)
            return
        }
        do {
            let updater = try StandaloneUpdater(runtime)
            alert.addButton(withTitle: "更新日志")
            if try StandaloneUpdate.isLocallySigned(at: runtime.bundle.bundleURL) {
                if ClientAbout.run(alert, onFeedback: sendFeedback) == .alertSecondButtonReturn {
                    updater.showNotes(updated: false)
                }
                return
            }
            var preferences = try StandalonePreferences.read(at: runtime.root)
            alert.addButton(withTitle: "检查更新…")
            alert.showsSuppressionButton = true
            alert.suppressionButton?.title = "以后自动安装更新"
            alert.suppressionButton?.state = preferences.automatic ? .on : .off
            let action = ClientAbout.run(alert, onFeedback: sendFeedback)
            if let checkbox = alert.suppressionButton, preferences.automatic != (checkbox.state == .on) {
                preferences.automatic = checkbox.state == .on
                try preferences.save(at: runtime.root)
            }
            if action == .alertSecondButtonReturn { updater.showNotes(updated: false) }
            if action == .alertThirdButtonReturn {
                setBusy(true)
                Task { await checkStandalone(updater, preferences: preferences) }
            }
        } catch { reportFailure(error.localizedDescription) }
    }

    private func checkStandalone(_ updater: StandaloneUpdater, preferences: StandalonePreferences) async {
        do {
            let result = try await updater.check(preferences: preferences, manual: true) {
                guard self.process != nil || self.watcher != nil else { return }
                let task = self.process
                try await Task.detached { [runtime = updater.runtime] in try runtime.shutdown(clientProcess: task) }.value
                self.stopWatcher()
                self.process = nil
            }
            setBusy(false)
            switch result {
            case .restart: NSApp.terminate(nil)
            case .continuing(let message):
                updateStatus = message
                let alert = NSAlert()
                alert.messageText = "鹏实 e 软件更新"
                alert.informativeText = message
                alert.runModal()
            }
        } catch {
            updateStatus = error.localizedDescription
            reportFailure(error.localizedDescription)
            if process == nil { open() }
        }
    }

    private func configureLauncherWindow() {
        window.title = generated ? appName : "P11 启动器"
        window.isReleasedWhenClosed = false
        if generated {
            window.styleMask = [.titled]
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.setContentSize(NSSize(width: 396, height: 158))
        }
        let title = NSTextField(labelWithString: generated ? "首次打开鹏实 e" : "Windows 客户端")
        title.font = .systemFont(ofSize: generated ? 20 : 23, weight: .semibold)
        badge.image = NSApp.applicationIconImage
        badge.imageScaling = .scaleProportionallyUpOrDown
        let heading = NSStackView(views: [badge, title])
        heading.spacing = 10
        let surface = NSStackView()
        surface.orientation = .vertical
        surface.alignment = .leading
        surface.spacing = 15
        surface.translatesAutoresizingMaskIntoConstraints = false
        status.maximumNumberOfLines = 4
        status.textColor = .secondaryLabelColor
        status.setAccessibilityLabel("状态")
        for (button, action) in [(select, #selector(chooseInstaller)), (openClient, #selector(open)),
                                 (update, #selector(checkUpdate)), (cancelInstall, #selector(cancel))] {
            button.target = self
            button.action = action
        }
        cancelInstall.isHidden = true
        progress.style = .bar
        progress.minValue = 0
        progress.maxValue = 1
        progress.isHidden = true
        let actions = NSStackView(views: [select, openClient, update])
        actions.spacing = 8
        actions.addArrangedSubview(cancelInstall)
        for row in [heading, status, progress] { surface.addArrangedSubview(row) }
        if !generated { surface.addArrangedSubview(actions) }
        let content = window.contentView!
        content.addSubview(surface)
        NSLayoutConstraint.activate([
            surface.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 24),
            surface.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -24),
            surface.centerYAnchor.constraint(equalTo: content.centerYAnchor),
            badge.widthAnchor.constraint(equalToConstant: 48),
            badge.heightAnchor.constraint(equalToConstant: 48),
            progress.widthAnchor.constraint(equalTo: surface.widthAnchor),
            status.widthAnchor.constraint(equalTo: surface.widthAnchor)
        ])
        window.center()
        showWindow()
    }

    @objc private func useClientIcon() {
        guard !busy else { return }
        showWindow()
        guard let runtime, let client else { finish("请先完成客户端安装。"); return }
        do {
            try ClientIcon.install(from: client, cache: runtime.root)
            iconError = nil
            finish("已使用客户端主程序图标。")
        } catch { finish(error.localizedDescription) }
    }

    @objc private func showWindow() {
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    private func reportFailure(_ message: String) {
        finish(message)
        if generated {
            let alert = NSAlert()
            alert.messageText = appName
            alert.informativeText = status.stringValue
            NSApp.activate()
            alert.runModal()
        } else {
            showWindow()
        }
    }

    @objc private func checkUpdate() {
        showWindow()
        guard !busy else { return }
        let previousStatus = status.stringValue
        setBusy(true)
        progressStatus("正在检查启动器更新", nil)
        Task {
            let restart = await LauncherUpdate.check(from: window) {
                if let runtime = self.runtime, self.process != nil || self.watcher != nil {
                    try await Task.detached { try runtime.shutdown() }.value
                    self.stopWatcher()
                    self.process = nil
                }
            }
            setBusy(false)
            status.stringValue = previousStatus
            if restart { NSApp.terminate(nil) }
        }
    }

    @objc private func cancel() {
        cancelWork?()
        cancelInstall.isEnabled = false
        progressStatus("正在取消安装", nil)
    }

    @objc private func chooseInstaller() {
        guard let runtime, !busy else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.exe]
        panel.prompt = "安装"
        guard panel.runModal() == .OK, let installer = panel.url else { return }
        startInstall(installer, runtime: runtime)
    }

    private func startInstall(_ installer: URL, runtime: Runtime) {
        guard FileManager.default.isReadableFile(atPath: installer.path) else {
            reportFailure(generated ? "无法读取内置客户端，请恢复完整应用。" : "无法读取所选安装包，请重新选择。")
            if generated { NSApp.terminate(nil) }
            return
        }
        if let shell = Bootstrap.shell(in: runtime.bundle) {
            assemble(shell, runtime: runtime, installer: installer)
            return
        }
        let shouldStop = process != nil || watcher != nil
        if shouldStop {
            let alert = NSAlert()
            alert.messageText = "退出当前客户端并运行安装包？"
            alert.addButton(withTitle: "继续安装")
            alert.addButton(withTitle: "取消")
            guard alert.runModal() == .alertFirstButtonReturn else { return }
            stopWatcher()
        }
        let standalone = WineEngine.portableEngine(for: runtime.bundle.bundleIdentifier) != nil
        if standalone {
            configureLauncherWindow()
            progressStatus("正在验证运行环境", nil)
        }
        setBusy(true)
        iconError = nil
        // The standalone payload is a tar archive. Only the extracted EXE has an icon.
        if !standalone {
            progressStatus("正在读取安装包图标", nil)
            do { try ClientIcon.install(from: installer, cache: runtime.root) }
            catch { iconError = error.localizedDescription }
            badge.image = NSApp.applicationIconImage
        }
        let report = reporter()
        let work = Task.detached {
            if shouldStop { try runtime.shutdown() }
            try Task.checkCancellation()
            try await runtime.prepareCache(report: report)
            return try await runtime.install(installer, report: report)
        }
        monitorInstallation(work) { [self] found in
            process = nil
            guard let selected = found ?? chooseInstalledClient(runtime) else {
                finish("未选择已安装的主程序。可重新选择安装包。")
                return
            }
            try runtime.remember(selected)
            client = selected
            if standalone || iconError != nil {
                do {
                    try ClientIcon.install(from: selected, cache: runtime.root)
                    iconError = nil
                } catch { iconError = error.localizedDescription }
            }
            try await configureAndLaunch(runtime, selected)
        }
    }

    private func assemble(_ shell: URL, runtime: Runtime, installer: URL?) {
        setBusy(true)
        progressStatus("正在准备 Wine", nil)
        let report = reporter()
        let work = Task.detached {
            try await Bootstrap.install(shell, runtime: runtime, installer: installer, report: report)
        }
        monitorInstallation(work) {
            self.setBusy(false)
            NSApp.terminate(nil)
        }
    }

    private func monitorInstallation<T>(_ work: Task<T, Error>, complete: @escaping (T) async throws -> Void) {
        cancelWork = { work.cancel() }
        cancelInstall.isHidden = false
        cancelInstall.isEnabled = true
        select.isHidden = true
        Task {
            defer {
                cancelWork = nil
                cancelInstall.isHidden = true
                select.isHidden = false
                if generated { window.orderOut(nil) }
            }
            do {
                let result = try await work.value
                cancelInstall.isHidden = true
                try await complete(result)
            } catch {
                if work.isCancelled && (error is CancellationError || (error as? URLError)?.code == .cancelled) {
                    finish("已取消安装。可重新选择安装包。")
                } else if generated {
                    window.orderOut(nil)
                    reportFailure(error.localizedDescription)
                    NSApp.terminate(nil)
                } else { finish(error.localizedDescription) }
            }
        }
    }

    private func chooseInstalledClient(_ runtime: Runtime) -> URL? {
        let panel = NSOpenPanel()
        panel.title = "选择已安装的客户端主程序"
        panel.message = "安装程序已退出。请选择主程序继续；若已取消安装，请点击“取消”返回。"
        panel.directoryURL = runtime.prefix.appendingPathComponent("drive_c")
        panel.allowedContentTypes = [.exe]
        return panel.runModal() == .OK ? panel.url : nil
    }

    @objc private func open() {
        guard !busy, let runtime, let client else { return }
        if let shell = Bootstrap.shell(in: runtime.bundle) {
            assemble(shell, runtime: runtime, installer: nil)
            return
        }
        if let process, process.isRunning {
            do {
                if let target = hiddenWindow {
                    if let app = NSRunningApplication(processIdentifier: process.processIdentifier), app.isHidden {
                        app.unhide()
                    }
                    try Bridge.showHidden(runtime, client: client, pid: target.pid, window: target.handle)
                    hiddenWindow = nil
                } else {
                    try Bridge.show(runtime, client: client)
                }
                if generated, let app = NSRunningApplication(processIdentifier: process.processIdentifier) {
                    focusClient(app)
                }
            } catch { reportFailure(error.localizedDescription) }
            return
        }
        setBusy(true)
        let report = reporter()
        Task {
            do {
                try await Task.detached { try await runtime.prepareCache(report: report) }.value
                try await configureAndLaunch(runtime, client)
            } catch {
                reportFailure(error.localizedDescription)
            }
        }
    }

    private func configureAndLaunch(_ runtime: Runtime, _ client: URL) async throws {
        progressStatus("正在启动客户端", nil)
        stopWatcher()
        let (monitor, events) = try await Task.detached {
            try Bridge.configure(runtime)
            return try Bridge.watch(runtime, client: client)
        }.value
        watcher = monitor
        let task = runtime.clientProcess(client)
        task.terminationHandler = { [weak self] finished in
            DispatchQueue.main.async {
                guard let self, self.process === finished else { return }
                self.process = nil
                self.hiddenWindow = nil
                if !self.busy && !self.quitting {
                    if self.clientQuitRequested {
                        NSApp.terminate(nil)
                    } else if let crash = ClientCrash(reason: finished.terminationReason, status: finished.terminationStatus) {
                        self.reportCrash(crash, runtime: runtime, client: client)
                    } else {
                        self.finish("客户端已退出。")
                    }
                }
            }
        }
        var compatibilityNotices: [String] = []
        do { try runtime.prepareClientNetwork(for: client) }
        catch { compatibilityNotices.append("网络兼容设置失败：\(error.localizedDescription)") }
        do {
            if let notice = try runtime.prepareBrowserGraphics(for: client) {
                compatibilityNotices.append(notice)
            }
        } catch { compatibilityNotices.append("图形参数准备失败：\(error.localizedDescription)") }
        let started = (["客户端已启动。"] + compatibilityNotices).joined(separator: "\n")
        do { try task.run() }
        catch { stopWatcher(); throw error }
        process = task
        Task {
            do {
                for try await line in events.bytes.lines {
                    guard watcher === monitor else { break }
                    if line == "quit" {
                        if quitting { continue }
                        NSLog("客户端确认结束会话。")
                        clientQuitRequested = true
                        // The native process exit may have been delivered first.
                        if process == nil { NSApp.terminate(nil) }
                        continue
                    }
                    guard process === task, task.isRunning else { continue }
                    if line == "visible" {
                        hiddenWindow = nil
                        status.stringValue = started
                        continue
                    }
                    let fields = line.split(separator: " ")
                    guard fields.count == 3, fields[0] == "hidden",
                          let pid = UInt32(fields[1]), let handle = UInt64(fields[2]) else {
                        throw LauncherFailure("无法读取客户端窗口状态。")
                    }
                    guard let app = NSRunningApplication(processIdentifier: task.processIdentifier) else { continue }
                    hiddenWindow = (pid, handle)
                    if !quitting { requestHide(app, task: task) }
                }
            } catch {
                if watcher === monitor && task.isRunning {
                    reportFailure(error.localizedDescription)
                }
            }
        }
        if generated && (iconError != nil || !compatibilityNotices.isEmpty) {
            reportFailure(started)
        } else {
            finish(started)
            if !generated && iconError == nil && compatibilityNotices.isEmpty { window.orderOut(nil) }
        }
    }

    private func reportCrash(_ crash: ClientCrash, runtime: Runtime, client: URL) {
        finish("客户端已退出（\(crash.reason)）。")
        guard generated else { showWindow(); return }
        reportFeedback(.crash(crash, message: status.stringValue), runtime: runtime, client: client)
    }

    private func reportFeedback(_ feedback: ClientFeedback, runtime: Runtime, client: URL?) {
        do {
            if let url = try feedback.prompt(runtime: runtime, client: client),
               !NSWorkspace.shared.open(url) {
                throw LauncherFailure("无法打开默认浏览器，请检查浏览器设置后再试。")
            }
        } catch {
            reportFailure("无法打开 GitHub 反馈页。\n\(error.localizedDescription)")
        }
    }

    private func requestHide(_ app: NSRunningApplication, task: Process) {
        guard !app.isHidden else { return }
        // A hide request can report false before Launch Services publishes the hidden state.
        let check = DispatchWorkItem { [weak self] in
            guard let self, self.process === task, task.isRunning, !app.isHidden else { return }
            self.status.stringValue = "客户端窗口已收起，系统尚未确认应用已隐藏。"
        }
        hideConfirmation = check
        DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: check)
        app.hide()
    }

    @objc private func clientDidHide(_ notification: Notification) {
        guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
              app.processIdentifier == process?.processIdentifier, hiddenWindow != nil else { return }
        hideConfirmation?.cancel()
        status.stringValue = "客户端窗口已收起。"
    }

    @objc private func clientActivated(_ notification: Notification) {
        guard hiddenWindow != nil, !quitting, let process, process.isRunning,
              let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
              app.processIdentifier == process.processIdentifier, app.isActive, !app.isHidden else { return }
        open()
    }

    private func stopWatcher() {
        if let watcher, watcher.isRunning { watcher.terminate() }
        watcher = nil
        hiddenWindow = nil
        clientQuitRequested = false
    }

    // Keep the menu on the launcher while the Wine window receives keystrokes.
    @objc private func requestMenu(_ note: Notification) {
        guard !quitting, let pid = note.userInfo?["clientPID"] as? Int32,
              pid == process?.processIdentifier, let app = NSRunningApplication(processIdentifier: pid),
              app.isActive, !NSRunningApplication.current.ownsMenuBar else { return }
        menuClient = app
        if !NSRunningApplication.current.activate(from: app) {
            menuClient = nil
            NSLog("无法切换到鹏实 e 菜单")
        }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        guard let app = menuClient else { return }
        menuClient = nil
        focusClient(app)
    }

    private func focusClient(_ app: NSRunningApplication) {
        NSApp.yieldActivation(to: app)
        if !app.activate(from: .current) { NSLog("无法将输入焦点交还鹏实 e 客户端") }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if generated {
            // Finder can deliver another reopen before Wine creates its first window.
            if !busy && !quitting { open() }
            return false
        }
        if !busy && process?.isRunning == true { open() }
        else {
            showWindow()
            if !busy && !hasVisibleWindows && client != nil { open() }
        }
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let workActivity { ProcessInfo.processInfo.endActivity(workActivity) }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if quitting { return .terminateLater }
        if busy {
            if !generated { showWindow() }
            return .terminateCancel
        }
        guard let runtime, process != nil || watcher != nil || shutdownIncomplete else { return .terminateNow }
        quitting = true
        shutdownIncomplete = true
        if runtime.engine == .wine10 { stopWatcher() }
        setBusy(true)
        progressStatus("正在退出客户端", nil)
        requestShutdown(runtime, sender: sender)
        return .terminateLater
    }

    private func requestShutdown(_ runtime: Runtime, sender: NSApplication) {
        let clientProcess = process
        let monitor = watcher
        let client = self.client
        Task.detached(priority: .userInitiated) { [weak self] in
            let result = Result {
                if let client, clientProcess?.isRunning == true { try Bridge.prepareQuit(runtime, client: client) }
                try runtime.shutdown(clientProcess: clientProcess, watcher: monitor)
            }
            // AppKit waits for terminateLater in modal-panel mode.
            RunLoop.main.perform(inModes: [.common, .modalPanel]) {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    switch result {
                    case .success:
                        self.shutdownIncomplete = false
                        sender.reply(toApplicationShouldTerminate: true)
                    case .failure(let error as SessionEndRejected) where self.generated:
                        if error.confirmRetry() {
                            self.requestShutdown(runtime, sender: sender)
                            return
                        }
                        self.quitting = false
                        self.finish(error.localizedDescription)
                        sender.reply(toApplicationShouldTerminate: false)
                    case .failure(let error):
                        self.quitting = false
                        self.reportFailure(error.localizedDescription)
                        sender.reply(toApplicationShouldTerminate: false)
                    }
                }
            }
        }
    }

    private func reporter() -> StatusReport {
        { [weak self] message, value in
            DispatchQueue.main.async { self?.progressStatus(message, value) }
        }
    }

    // Wine owns the window. The launcher must still receive Quit while it manages that session.
    private func updateActivity() {
        guard generated else { return }
        if busy || process != nil {
            guard workActivity == nil else { return }
            workActivity = ProcessInfo.processInfo.beginActivity(
                options: .userInitiatedAllowingIdleSystemSleep, reason: "管理鹏实 e 客户端会话")
        } else if let workActivity {
            ProcessInfo.processInfo.endActivity(workActivity)
            self.workActivity = nil
        }
    }

    private func setBusy(_ value: Bool) {
        busy = value
        updateActivity()
        select.isEnabled = !value && runtime != nil
        openClient.isHidden = client == nil
        openClient.isEnabled = !value
        update.isEnabled = !value
        progress.isHidden = !value
        if !value { progress.stopAnimation(nil) }
    }

    private func progressStatus(_ message: String, _ value: Double?) {
        status.stringValue = message
        progress.isIndeterminate = value == nil
        if let value { progress.doubleValue = value }
        else { progress.startAnimation(nil) }
    }

    private func finish(_ message: String) {
        setBusy(false)
        badge.image = NSApp.applicationIconImage
        status.stringValue = message + (iconError.map { "\n图标：\($0)" } ?? "")
    }
}

MainActor.assumeIsolated {
    let application = NSApplication.shared
    let launcher = Launcher()
    application.setActivationPolicy(.regular)
    application.delegate = launcher
    application.run()
    withExtendedLifetime(launcher) {}
}
