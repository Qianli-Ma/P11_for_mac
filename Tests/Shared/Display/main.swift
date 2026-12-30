import Foundation

let bundle = Bundle(path: CommandLine.arguments[1])!
let runtime = try AppBinding.read(from: bundle).runtime(bundle: bundle)
let probe = runtime.clientProcess(URL(fileURLWithPath: CommandLine.arguments[2]))
try probe.run()
probe.waitUntilExit()
exit(probe.terminationStatus)
