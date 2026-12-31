import Foundation

@main struct CheckWatcher {
    static func main() throws {
        let bundle = Bundle(path: CommandLine.arguments[1])!
        let root = bundle.bundleURL.deletingLastPathComponent()
        let runtime = try Runtime(bundle: bundle, root: root, cacheRoot: root)
        let (watcher, events) = try Bridge.watch(runtime, client: root.appendingPathComponent("unused.exe"))
        // A running, reachable Wine server must not block a second session check.
        try runtime.checkWineSession()
        print(watcher.processIdentifier)
        fflush(stdout)
        withExtendedLifetime((watcher, events)) {
            _ = readLine()
            // Skip Swift cleanup so the kernel alone closes the launcher handles.
            _exit(0)
        }
    }
}
