import Foundation

@main struct CheckSession {
    static func main() throws {
        let bundle = Bundle(path: CommandLine.arguments[1])!
        let root = URL(fileURLWithPath: CommandLine.arguments[2])
        let engine = WineEngine(rawValue: CommandLine.arguments[3])!
        let runtime = try Runtime(bundle: bundle, root: root, cacheRoot: root, engine: engine)
        do {
            if CommandLine.arguments[4] == "quit" {
                try runtime.shutdown()
            } else {
                try Bridge.configure(runtime)
            }
        } catch let error as LauncherFailure {
            print(error.localizedDescription)
        }
    }
}
