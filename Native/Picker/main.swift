import AppKit
import UniformTypeIdentifiers

struct Options {
    var mode = "open"
    var multi = false
    var title: String?
    var dir: String?
    var name: String?
    var types: [String] = []
    var out: String?
}

func parse(_ args: [String]) -> Options? {
    var o = Options()
    var i = 1
    func next() -> String? { i += 1; return i < args.count ? args[i] : nil }
    while i < args.count {
        switch args[i] {
        case "--mode": guard let v = next() else { return nil }; o.mode = v
        case "--multi": o.multi = true
        case "--title": o.title = next()
        case "--dir": o.dir = next()
        case "--name": o.name = next()
        case "--types":
            o.types = (next() ?? "").split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
                .filter { !$0.isEmpty && $0 != "*" }
        case "--out": o.out = next()
        default: return nil
        }
        i += 1
    }
    return o.out == nil ? nil : o
}

func write(_ paths: [String], to out: String) {
    let text = ([paths.isEmpty ? "CANCEL" : "OK"] + paths).joined(separator: "\n") + "\n"
    do { try text.write(toFile: out, atomically: true, encoding: .utf8) }
    catch { FileHandle.standardError.write(Data(error.localizedDescription.utf8)); exit(2) }
}

guard let opts = parse(CommandLine.arguments) else {
    FileHandle.standardError.write("usage: macpicker --mode open|save|folder ... --out FILE\n".data(using: .utf8)!)
    exit(2)
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
app.activate()

let panel: NSSavePanel
if opts.mode == "save" {
    let save = NSSavePanel()
    save.title = "保存"
    save.canCreateDirectories = true
    if let name = opts.name { save.nameFieldStringValue = name }
    panel = save
} else {
    let open = NSOpenPanel()
    open.title = opts.mode == "folder" ? "选择文件夹" : "打开"
    open.canChooseFiles = opts.mode != "folder"
    open.canChooseDirectories = opts.mode == "folder"
    open.allowsMultipleSelection = opts.multi
    open.resolvesAliases = true
    panel = open
}

if let title = opts.title { panel.message = title }
if let dir = opts.dir { panel.directoryURL = URL(fileURLWithPath: dir, isDirectory: true) }
let utTypes = opts.types.compactMap { UTType(filenameExtension: $0) }
if !utTypes.isEmpty { panel.allowedContentTypes = utTypes }
panel.level = .floating

guard panel.runModal() == .OK else { write([], to: opts.out!); exit(1) }

let urls = (panel as? NSOpenPanel)?.urls ?? panel.url.map { [$0] } ?? []
write(urls.map(\.path), to: opts.out!)
exit(urls.isEmpty ? 1 : 0)
