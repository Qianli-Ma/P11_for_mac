import Foundation

try MainActor.assumeIsolated {
    let fm = FileManager.default
    let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try fm.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: root) }
    let source = root.appendingPathComponent("Download.app")
    try fm.createDirectory(at: source, withIntermediateDirectories: true)
    let folder = root.appendingPathComponent("Applications")
    try fm.createDirectory(at: folder, withIntermediateDirectories: true)
    precondition(InstallPrompt.shouldOffer(source, home: root, skipped: false))
    precondition(!InstallPrompt.shouldOffer(source, home: root, skipped: true))
    precondition(!InstallPrompt.shouldOffer(URL(fileURLWithPath: "/Applications/P11 Packager.app"), home: root, skipped: false))
    let copy = try InstallPrompt.install(source, in: folder)
    precondition(!InstallPrompt.shouldOffer(copy, home: root, skipped: false))
    precondition(fm.fileExists(atPath: source.path))
    let marker = copy.appendingPathComponent("existing")
    try Data().write(to: marker)
    do {
        _ = try InstallPrompt.install(source, in: folder)
        fatalError("Overwrote installation")
    } catch CocoaError.fileWriteFileExists {}
    precondition(fm.fileExists(atPath: marker.path))
    print("Install checks passed")
}
