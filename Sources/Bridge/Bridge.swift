import Foundation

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
        try run(runtime, ["reg", "import", resources.appendingPathComponent("Display.reg").path, "/reg:64"])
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

    static func show(_ runtime: Runtime, client: URL) throws {
        try run(runtime, [runtime.bundle.resourceURL!.appendingPathComponent("Window.exe").path,
                          "show", client.lastPathComponent])
    }

    static func showHidden(_ runtime: Runtime, client: URL, pid: UInt32, window: UInt64) throws {
        try run(runtime, [runtime.bundle.resourceURL!.appendingPathComponent("Window.exe").path,
                          "show-hidden", client.lastPathComponent, String(pid), String(window)])
    }

    static func watch(_ runtime: Runtime, client: URL) throws -> (Process, FileHandle) {
        let task = runtime.wineProcess([runtime.bundle.resourceURL!.appendingPathComponent("Window.exe").path,
                                        "watch", client.lastPathComponent], directory: runtime.root)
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
