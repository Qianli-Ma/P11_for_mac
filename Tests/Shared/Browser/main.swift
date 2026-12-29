import Foundation

let args = CommandLine.arguments
let scratch = URL(fileURLWithPath: args[1]).resolvingSymlinksInPath()
let bundle = Bundle(path: args[2])!
let source = bundle.url(forResource: "PenglabBrowserCompat", withExtension: "dll")!
let fm = FileManager.default

func check(_ profile: BrowserCompatibility, input: String, expected: String) throws {
    let root = scratch.appendingPathComponent(profile.version)
    try fm.createDirectory(at: root, withIntermediateDirectories: false)
    let browser = root.appendingPathComponent("WeChatAppEx.exe")
    let dll = root.appendingPathComponent("PenglabBrowserCompat.dll")
    let backup = root.appendingPathComponent("BrowserOriginals/\(profile.original).exe")
    try fm.copyItem(atPath: input, toPath: browser.path)

    for _ in 0..<2 {
        try profile.prepare(browser: browser, root: root, bundle: bundle)
        let digest = try fileDigest(browser).hash
        precondition(digest == expected)
        precondition(fm.contentsEqual(atPath: backup.path, andPath: input))
        precondition(fm.contentsEqual(atPath: dll.path, andPath: source.path))
    }

    let altered = Data("changed".utf8)
    for file in [dll, backup, browser] {
        let intact = try Data(contentsOf: file)
        try altered.write(to: file)
        do {
            try profile.prepare(browser: browser, root: root, bundle: bundle)
            preconditionFailure("Accepted a mismatched \(file.lastPathComponent)")
        } catch is LauncherFailure {
            let preserved = try Data(contentsOf: file)
            precondition(preserved == altered)
        }
        try intact.write(to: file)
    }
    print("PASS", profile.version, "browser output, backup, repeat launch and mismatch checks")
}

let expected34 = "bf8d2e654cec3fa14b17cfe2365ef954c65b3d48e71647c2150537ad7d800fc3"
try check(.v34, input: args[3], expected: expected34)
try check(.v35, input: args[4], expected: "184fbe4d6d63be69c1a8b6610486c8cef6179e0d665d0d70f1efe830a0edd41d")

// Exercise the launcher's selection using the exported app's actual engine settings.
let runtime = try Runtime(bundle: bundle, root: scratch, cacheRoot: scratch)
let client = runtime.prefix.appendingPathComponent("drive_c/penglab.exe")
let directory = client.deletingLastPathComponent().appendingPathComponent("3.4.0.2803/runtime")
try fm.createDirectory(at: directory, withIntermediateDirectories: true)
let browser = directory.appendingPathComponent("WeChatAppEx.exe")
let dll = directory.appendingPathComponent("PenglabBrowserCompat.dll")
try fm.copyItem(atPath: args[5], toPath: client.path)
try fm.copyItem(atPath: args[3], toPath: browser.path)
for _ in 0..<2 {
    let notice = try runtime.prepareBrowserGraphics(for: client)
    let digest = try fileDigest(browser).hash
    guard notice == nil, digest == expected34,
          fm.contentsEqual(atPath: dll.path, andPath: source.path) else {
        print("FAIL Wine", runtime.engine.rawValue, "did not activate the 3.4 browser component", digest, notice ?? "")
        exit(1)
    }
}
print("PASS Wine", runtime.engine.rawValue, "3.4 browser component active on first and repeat launch")
