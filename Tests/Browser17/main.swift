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

try check(.v34, input: args[3], expected: "bf8d2e654cec3fa14b17cfe2365ef954c65b3d48e71647c2150537ad7d800fc3")
try check(.v35, input: args[4], expected: "184fbe4d6d63be69c1a8b6610486c8cef6179e0d665d0d70f1efe830a0edd41d")
