import Foundation
import SystemConfiguration

enum Bridge {
    static func configure(_ runtime: Runtime) throws {
        let resources = runtime.bundle.resourceURL!
        let helper = runtime.root.appendingPathComponent("macpicker")
        let target = runtime.bundle.bundleURL.appendingPathComponent("Contents/Helpers/macpicker.app/Contents/MacOS/macpicker")
        if (try? FileManager.default.destinationOfSymbolicLink(atPath: helper.path)) != target.path {
            let temporary = runtime.root.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createSymbolicLink(at: temporary, withDestinationURL: target)
            guard rename(temporary.path, helper.path) == 0 else { throw POSIXError(.EIO) }
        }
        // The client hosting the COM file dialog is x64. Leave the 32-bit installer's dialog alone.
        let dll = runtime.prefix.appendingPathComponent("drive_c/windows/system32/macfiledlg.dll")
        try Data(contentsOf: resources.appendingPathComponent("macfiledlg.dll")).write(to: dll, options: .atomic)
        try runtime.applyDisplaySettings()
        if runtime.bundle.bundleIdentifier?.hasPrefix(AppBinding.identifierPrefix) == true {
            // Only the P11 client uses the rebuilt shell. The signed Wine cache stays intact.
            let shell = resources.appendingPathComponent("shell32.dll")
            let destination = runtime.prefix.appendingPathComponent("drive_c/windows/system32/shell32.dll")
            let contents = try Data(contentsOf: shell)
            if try Data(contentsOf: destination) != contents {
                try contents.write(to: destination, options: .atomic)
            }
            try run(runtime, ["reg", "add", "HKCU\\Software\\Wine\\AppDefaults\\penglab.exe\\DllOverrides",
                              "/v", "shell32", "/d", "native,builtin", "/f"])
        }
    }

    static func prepareConnectionSettings(_ runtime: Runtime, client: URL) throws {
        guard let settings = SCDynamicStoreCopyProxies(nil) as? [String: Any] else {
            throw LauncherFailure("无法读取 macOS 自动代理设置。")
        }
        if settings[kSCPropNetProxiesProxyAutoDiscoveryEnable as String] as? Bool == true ||
            settings[kSCPropNetProxiesProxyAutoConfigEnable as String] as? Bool == true { return }
        try run(runtime, [runtime.bundle.resourceURL!.appendingPathComponent("Window.exe").path,
                          "prepare-network", client.lastPathComponent])
    }

    static func show(_ runtime: Runtime, client: URL) throws {
        try run(runtime, [runtime.bundle.resourceURL!.appendingPathComponent("Window.exe").path,
                          "show", client.lastPathComponent])
    }

    static func prepareQuit(_ runtime: Runtime, client: URL) throws {
        guard runtime.engine == .wine17, client.lastPathComponent.lowercased() == "penglab.exe" else { return }
        do {
            try run(runtime, [runtime.bundle.resourceURL!.appendingPathComponent("Window.exe").path,
                              "prepare-quit", client.lastPathComponent])
        } catch {
            throw LauncherFailure("无法确认鹏实 e 主窗口已收起。请检查是否有待处理的窗口。\n\(error.localizedDescription)")
        }
    }

    static func showHidden(_ runtime: Runtime, client: URL, pid: UInt32, window: UInt64) throws {
        try run(runtime, [runtime.bundle.resourceURL!.appendingPathComponent("Window.exe").path,
                          "show-hidden", client.lastPathComponent, String(pid), String(window)])
    }

    static func watcherProcess(_ runtime: Runtime, client: URL) -> Process {
        // The watcher starts explorer.exe, which publishes the desktop's monitor layout.
        let arguments = [runtime.bundle.resourceURL!.appendingPathComponent("Window.exe").path,
                         "watch", client.lastPathComponent]
        switch runtime.engine {
        case .wine10, .wine17:
            return runtime.bundledWineProcess(arguments, directory: runtime.root)
        case .wine11:
            return runtime.wineProcess(arguments, directory: runtime.root)
        }
    }

    static func watch(_ runtime: Runtime, client: URL) throws -> (Process, FileHandle) {
        let task = watcherProcess(runtime, client: client)
        let pipe = Pipe()
        task.standardOutput = pipe
        try task.run()
        guard pipe.fileHandleForReading.readData(ofLength: 1) == Data([49]) else {
            throw NSError(domain: "文档窗口监视器启动失败", code: 1)
        }
        return (task, pipe.fileHandleForReading)
    }

    private static func run(_ runtime: Runtime, _ args: [String]) throws {
        let task = runtime.wineProcess(args, directory: runtime.root)
        try task.run()
        task.waitUntilExit()
        guard task.terminationStatus == 0 else {
            throw NSError(domain: "Wine " + args[0], code: Int(task.terminationStatus))
        }
    }
}
