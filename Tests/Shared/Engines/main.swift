import Foundation

let packager = Bundle(path: CommandLine.arguments[1])!
let root = FileManager.default.temporaryDirectory
let profile = root.appendingPathComponent(UUID().uuidString)
let shortCache = URL(fileURLWithPath: "/Users/test/Library/Application Support/P11 Generator")
let fresh = try Runtime(bundle: packager, root: profile, cacheRoot: shortCache, engine: .wine10)
precondition(fresh.setupMode == .nativeProgress)
let deepCache = shortCache.appendingPathComponent(String(repeating: "nest/", count: 20))
let deep = try Runtime(bundle: packager, root: profile, cacheRoot: deepCache, engine: .wine10)
precondition(deep.setupMode == .wineDialog)
try FileManager.default.createDirectory(at: fresh.prefix, withIntermediateDirectories: true)
precondition(fresh.setupMode == .existing && deep.setupMode == .existing)
try FileManager.default.removeItem(at: profile)

if #available(macOS 27.0, *) {
    precondition(WineEngine.exportChoices.map(\.rawValue) == ["17.0", "11.0", "10.0"])
    precondition(WineEngine.recommended.rawValue == "17.0")
} else if #available(macOS 26.4, *) {
    precondition(WineEngine.exportChoices == [.wine11, .wine10])
    precondition(WineEngine.recommended == .wine11)
} else {
    precondition(WineEngine.exportChoices == [.wine10])
    precondition(WineEngine.recommended == .wine10)
}

// Published build 20 names plus a new Wine 17 build in the same release.
let names = ["P11-Menu-Wine10-b20.zip", "P11-Menu-Wine11-b20.zip", "P11-Menu-Wine17-b21.zip"]
let base = URL(string: "https://github.com/Qianli-Ma/P11_for_mac/releases/download/p11-standalone/")!
let assets = names.flatMap { [$0, $0 + ".sig"] }.map {
    LauncherRelease.Asset(name: $0, browser_download_url: base.appendingPathComponent($0))
}
let release = LauncherRelease(tag_name: "p11-standalone", body: nil, draft: false, prerelease: true, assets: assets)

func check(_ engine: WineEngine, id: String, version: String, minimum: String, archive: String, build: Int) throws {
    precondition(WineEngine.portableEngine(for: id) == engine)
    precondition(engine.minimumSystem == minimum)
    let update = try StandaloneUpdate.select(in: release, engine: engine, current: 19)
    precondition(update?.build == build && update?.archive.lastPathComponent == archive)
    precondition(update?.signature.lastPathComponent == archive + ".sig")
    let current = try StandaloneUpdate.select(in: release, engine: engine, current: build)
    precondition(current == nil)

    if !WineEngine.exportChoices.contains(engine) {
        do {
            _ = try Runtime(bundle: packager, root: root, cacheRoot: root, engine: engine)
            preconditionFailure("Unsupported Wine version accepted")
        } catch let error as LauncherFailure {
            precondition(error.message.contains("Wine \(version) 需要 macOS \(minimum)"))
        }
        return
    }
    let runtime = try Runtime(bundle: packager, root: root, cacheRoot: root, engine: engine)
    precondition(runtime.settings.WineVersion == version)
    let client = URL(fileURLWithPath: "/test/penglab.exe")
    let task = runtime.clientProcess(client)
    let watcher = Bridge.watcherProcess(runtime, client: client)
    let arguments = [packager.bundlePath + "/Contents/Resources/Window.exe", "watch", "penglab.exe"]
    precondition(watcher.environment?["WINEPREFIX"] == runtime.prefix.path)
    switch engine {
    case .wine10:
        precondition(watcher.executableURL?.path == packager.bundlePath + "/Contents/MacOS/wine")
        precondition(watcher.arguments == arguments)
    case .wine11:
        precondition(watcher.executableURL == runtime.wine)
        precondition(watcher.arguments == arguments)
    case .wine17:
        precondition(watcher.executableURL == task.executableURL, "Wine 17 watcher must use the client loader")
        precondition(watcher.arguments == [packager.bundlePath + "/Contents/MacOS/wine"] + arguments)
    }
    if engine == .wine17 {
        precondition(task.executableURL?.lastPathComponent == "Wine4K")
        precondition(task.arguments == [packager.bundlePath + "/Contents/MacOS/wine", "/test/penglab.exe"])
        precondition(runtime.settings.WineBytes == 1_626_604_585)
    } else {
        precondition(task.executableURL?.lastPathComponent == "wine")
        precondition(task.arguments == ["/test/penglab.exe"])
    }
    precondition(runtime.settings.WineURL.hasSuffix("/v\(version)/MetalSharp-Wine-\(version)-arm64.zip"))
}

try check(.wine10, id: "org.p11.client.portable.wine10", version: "10.0", minimum: "15.0",
          archive: "P11-Menu-Wine10-b20.zip", build: 20)
try check(.wine11, id: "org.p11.client.portable.wine11", version: "11.0", minimum: "26.4",
          archive: "P11-Menu-Wine11-b20.zip", build: 20)
try check(.wine17, id: "org.p11.client.portable.wine17", version: "17.0", minimum: "27.0",
          archive: "P11-Menu-Wine17-b21.zip", build: 21)
print("PASS Wine exports, system requirements, watcher loaders, bundled settings and update selection", WineEngine.recommended.rawValue)
