import Foundation

extension Runtime {
    func clientProcess(_ client: URL) -> Process {
        let task = bundledWineProcess([client.path], directory: client.deletingLastPathComponent())
        // WineMetalGL mode emulation hides secondary screens from Qt menus and modal dialogs.
        task.environment?["WINEMETALGL_EMULATE_MODES"] = "0"
        return task
    }
}
