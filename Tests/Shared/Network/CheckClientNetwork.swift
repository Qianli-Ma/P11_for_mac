import Foundation

// Check the launcher's version selection against a real export, without starting the client.
@main struct CheckClientNetwork {
    static func main() throws {
        let bundle = Bundle(path: CommandLine.arguments[1])!
        let binding = try AppBinding.read(from: bundle)
        let source = try binding.runtime(bundle: bundle).recordedClient()!
        let scratch = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
        let runtime = try Runtime(bundle: bundle, root: scratch, cacheRoot: binding.cache)
        precondition(runtime.wine.path == CommandLine.arguments[3])
        precondition(runtime.prefix.path == ProcessInfo.processInfo.environment["WINEPREFIX"])

        // Keep every write inside the test directory, even if given a different client build.
        let client = scratch.appendingPathComponent("penglab.exe")
        try FileManager.default.copyItem(at: source, to: client)
        try runtime.prepareClientNetwork(for: client)
        print("Checking Wine", runtime.engine.rawValue, "launcher settings")
    }
}
