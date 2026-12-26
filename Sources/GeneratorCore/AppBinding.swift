import Darwin
import Foundation

struct AppBinding: Codable {
    static let identifierPrefix = "org.p11.client."
    private static let filename = "ClientBinding.plist"

    let id: UUID
    let applicationPath: String
    let dataPath: String
    let cachePath: String

    var identifier: String { Self.identifierPrefix + id.uuidString.lowercased() }
    var data: URL { URL(fileURLWithPath: dataPath, isDirectory: true) }
    var cache: URL { URL(fileURLWithPath: cachePath, isDirectory: true) }

    static func read(from bundle: Bundle) throws -> Self {
        try read(at: bundle.bundleURL, identifier: bundle.bundleIdentifier)
    }

    static func read(at application: URL, identifier: String?) throws -> Self {
        let file = application.appendingPathComponent("Contents/Resources/" + filename)
        guard let binding = try? PropertyListDecoder().decode(Self.self, from: Data(contentsOf: file)),
              binding.identifier == identifier,
              path(for: application).path == binding.applicationPath else {
            throw LauncherFailure("无法确认这个应用的资料归属。请将应用放回原来的位置，或在 P11 Packager 中导出新的副本。")
        }
        guard binding.dataPath.hasPrefix("/"), binding.cachePath.hasPrefix("/"),
              binding.data.resolvingSymlinksInPath().path == binding.dataPath,
              try binding.data.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true else {
            throw LauncherFailure("找不到这个应用绑定的资料目录。请从备份恢复原目录后重试。")
        }
        return binding
    }

    func write(in application: URL) throws {
        let destination = application.appendingPathComponent("Contents/Resources/" + Self.filename)
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .xml
        try encoder.encode(self).write(to: destination, options: .withoutOverwriting)
    }

    func runtime(bundle: Bundle, engine: WineEngine? = nil) throws -> Runtime {
        try Runtime(bundle: bundle, root: data, cacheRoot: cache, engine: engine)
    }

    static func path(for app: URL) -> URL {
        app.deletingLastPathComponent().standardizedFileURL.resolvingSymlinksInPath()
            .appendingPathComponent(app.lastPathComponent, isDirectory: true)
    }
}

// Open the data directory itself so that inspecting or locking an old prefix writes nothing.
final class ClientDataLock {
    private let descriptor: Int32

    init(_ data: URL) throws {
        let fd = open(data.path, O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW)
        guard fd >= 0 else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else {
            let error = errno
            close(fd)
            if error == EWOULDBLOCK {
                throw LauncherFailure("该应用的资料正在使用。请正常退出客户端后重试。")
            }
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(error))
        }
        descriptor = fd
    }

    deinit { close(descriptor) }
}
