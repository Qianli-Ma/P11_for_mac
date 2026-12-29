import AppKit

extension SessionEndRejected {
    @MainActor func confirmRetry() -> Bool {
        let alert = NSAlert()
        alert.messageText = "鹏实 e 尚未退出"
        alert.informativeText = localizedDescription
        alert.addButton(withTitle: "取消退出")
        alert.addButton(withTitle: "重试退出")
        NSApp.activate()
        return alert.runModal() == .alertSecondButtonReturn
    }
}
