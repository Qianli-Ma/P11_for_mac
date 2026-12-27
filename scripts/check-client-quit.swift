import AppKit
import Darwin
import Foundation

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

guard CommandLine.arguments.count == 2 else {
    fail("用法：check-client-quit 已启动的自行打包版.app")
}

let target = URL(fileURLWithPath: CommandLine.arguments[1]).standardizedFileURL.path
let related = NSWorkspace.shared.runningApplications.filter {
    $0.executableURL?.standardizedFileURL.path.hasPrefix(target + "/") == true
}
guard let supervisor = related.first(where: {
          $0.executableURL?.lastPathComponent == "P11" && $0.activationPolicy == .regular
      }),
      let client = related.first(where: {
          // The launcher uses this symlink. Browser helpers run the resolved Wine executable.
          $0.executableURL?.standardizedFileURL.path == target + "/Contents/MacOS/wine"
              && $0.activationPolicy == .accessory
      }) else {
    fail("找不到正在运行的 P11 主管和 Wine 客户端")
}

let bindingURL = URL(fileURLWithPath: target).appendingPathComponent("Contents/Resources/ClientBinding.plist")
guard let data = try? Data(contentsOf: bindingURL),
      let binding = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
      let directory = binding["dataPath"] as? String else {
    fail("找不到该应用绑定的数据目录")
}

print("Quit client \(client.processIdentifier), supervisor \(supervisor.processIdentifier)")
guard client.terminate() else { fail("系统拒绝客户端 Quit") }
let deadline = Date().addingTimeInterval(35)
while !client.isTerminated || !supervisor.isTerminated {
    if Date() >= deadline { fail("Quit 后客户端或 P11 主管仍在运行") }
    RunLoop.current.run(until: Date().addingTimeInterval(0.2))
}

let descriptor = open(directory, O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW)
guard descriptor >= 0 else { fail("无法打开独立数据目录") }
guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else {
    close(descriptor)
    fail("Quit 后应用的数据锁仍被占用")
}
close(descriptor)
print("PASS: client and supervisor exited; data lock released")
