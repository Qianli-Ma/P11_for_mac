import AppKit

@MainActor
final class StandaloneDialog: NSObject, NSWindowDelegate {
    private let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 498, height: 394),
                                  styleMask: [.titled, .closable], backing: .buffered, defer: false)
    private let heading = NSTextField(labelWithString: "鹏实 e 有新版本")
    private let detail = NSTextField(labelWithString: "")
    private let reminder = NSTextField(labelWithString: "更新会保留聊天记录、个人文件和当前 Wine 版本。")
    private let checkbox = NSButton(checkboxWithTitle: "以后自动安装更新", target: nil, action: nil)
    private let primary = NSButton(title: "安装并重新启动", target: nil, action: nil)
    private let secondary = NSButton(title: "稍后提醒", target: nil, action: nil)
    private let phase = NSTextField(labelWithString: "")
    private let meter = NSProgressIndicator()
    private let log = NSTextView()
    private let historyButton = NSButton(title: "历史版本 ⌄", target: nil, action: nil)
    private let notes: [String]
    private let history: String
    private let target: String
    private let engine: String
    private var expanded = false
    private var cancelDownload: (() -> Void)?

    var automatic: Bool {
        get { checkbox.state == .on }
        set { checkbox.state = newValue ? .on : .off }
    }

    init(current: String, target: String, engine: String, size: Int?, notes: [String], history: String) {
        self.notes = notes
        self.history = history
        self.target = target
        self.engine = engine
        super.init()
        window.title = "鹏实 e 软件更新"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isReleasedWhenClosed = false
        window.delegate = self
        let content = window.contentView!
        let icon = NSImageView(image: NSApp.applicationIconImage)
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.frame = NSRect(x: 22, y: 324, width: 66, height: 66)
        heading.font = .systemFont(ofSize: 20, weight: .semibold)
        heading.frame = NSRect(x: 100, y: 356, width: 374, height: 28)
        detail.stringValue = "\(current)  →  \(target)    ·    \(engine)"
        if let size {
            detail.stringValue += "    ·    " + ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file)
        }
        detail.textColor = .secondaryLabelColor
        detail.frame = NSRect(x: 100, y: 332, width: 374, height: 20)
        configureLog(in: content)
        let shield = NSImageView()
        shield.image = NSImage(systemSymbolName: "checkmark.shield", accessibilityDescription: nil)
        shield.contentTintColor = .systemGreen
        shield.frame = NSRect(x: 25, y: 100, width: 18, height: 18)
        reminder.textColor = .secondaryLabelColor
        reminder.font = .systemFont(ofSize: 12.5)
        reminder.frame = NSRect(x: 48, y: 99, width: 426, height: 19)
        checkbox.state = .off
        checkbox.frame = NSRect(x: 24, y: 67, width: 280, height: 22)
        phase.frame = NSRect(x: 24, y: 69, width: 450, height: 20)
        meter.frame = NSRect(x: 24, y: 56, width: 450, height: 10)
        meter.style = .bar
        meter.maxValue = 1
        meter.setAccessibilityLabel("更新包下载进度")
        phase.isHidden = true
        meter.isHidden = true
        for control in [icon, heading, detail, shield, reminder, checkbox, phase, meter] {
            content.addSubview(control)
        }
        primary.keyEquivalent = "\r"
        primary.action = #selector(accept)
        secondary.keyEquivalent = "\u{1b}"
        secondary.action = #selector(dismiss)
        for button in [primary, secondary] {
            button.target = self
            button.controlSize = .large
        }
        let actions = NSStackView(views: [secondary, primary])
        actions.translatesAutoresizingMaskIntoConstraints = false
        actions.spacing = 10
        content.addSubview(actions)
        NSLayoutConstraint.activate([
            actions.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -24),
            actions.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -16)
        ])
        window.center()
    }

    func confirm() -> Bool {
        guard !window.isVisible else { return false }
        NSApp.activate()
        let answer = NSApp.runModal(for: window)
        window.orderOut(nil)
        return answer == .OK
    }

    func beginDownload(cancel: @escaping () -> Void) {
        cancelDownload = cancel
        heading.stringValue = "正在更新鹏实 e"
        checkbox.isHidden = true
        primary.isHidden = true
        secondary.title = "取消下载"
        phase.stringValue = "正在下载更新"
        phase.isHidden = false
        meter.isHidden = false
        meter.isIndeterminate = true
        meter.startAnimation(nil)
        window.makeKeyAndOrderFront(nil)
    }

    func progress(_ fraction: Double) {
        guard cancelDownload != nil else { return }
        meter.isIndeterminate = false
        meter.doubleValue = fraction
        phase.stringValue = "正在下载更新    \(Int(fraction * 100))%"
    }

    func status(_ text: String) {
        cancelDownload = nil
        window.standardWindowButton(.closeButton)?.isEnabled = false
        secondary.isEnabled = false
        phase.stringValue = text
        meter.stopAnimation(nil)
        meter.isIndeterminate = false
        meter.doubleValue = 1
    }

    func close() {
        cancelDownload = nil
        meter.stopAnimation(nil)
        window.orderOut(nil)
    }

    func showNotes(updated: Bool) {
        heading.stringValue = updated ? "已更新至 \(target)" : "鹏实 e 更新日志"
        detail.stringValue = "\(target)    ·    独立安装版    ·    \(engine)"
        reminder.stringValue = updated ? "已保留聊天记录、个人文件和当前 Wine 版本。" : "以上为 Mac 独立安装版更新内容。"
        checkbox.isHidden = true
        secondary.isHidden = true
        primary.title = "好"
        _ = confirm()
    }

    @objc private func accept() {
        NSApp.stopModal(withCode: .OK)
    }

    @objc private func dismiss() {
        if NSApp.modalWindow === window {
            NSApp.stopModal(withCode: .cancel)
        } else if let cancelDownload {
            status("正在取消下载…")
            meter.isHidden = true
            cancelDownload()
        }
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        dismiss()
        return false
    }

    private func configureLog(in content: NSView) {
        let box = NSBox(frame: NSRect(x: 24, y: 130, width: 450, height: 180))
        box.boxType = .custom
        box.titlePosition = .noTitle
        box.contentViewMargins = .zero
        box.cornerRadius = 14
        box.fillColor = .controlBackgroundColor
        box.borderColor = .separatorColor
        box.borderWidth = 1
        content.addSubview(box)
        let title = NSTextField(labelWithString: "更新日志")
        title.font = .systemFont(ofSize: 14, weight: .semibold)
        title.frame = NSRect(x: 14, y: 144, width: 150, height: 22)
        historyButton.isBordered = false
        historyButton.contentTintColor = .linkColor
        historyButton.alignment = .right
        historyButton.target = self
        historyButton.action = #selector(toggleHistory)
        historyButton.isHidden = history.isEmpty
        historyButton.frame = NSRect(x: 300, y: 144, width: 132, height: 24)
        let scroll = NSScrollView(frame: NSRect(x: 10, y: 10, width: 428, height: 128))
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        log.frame = scroll.contentView.bounds
        log.isEditable = false
        log.drawsBackground = false
        log.isVerticallyResizable = true
        log.autoresizingMask = [.width]
        log.textContainer?.widthTracksTextView = true
        log.setAccessibilityLabel("版本更新内容")
        scroll.documentView = log
        for view in [title, historyButton, scroll] { box.contentView!.addSubview(view) }
        renderLog()
    }

    @objc private func toggleHistory() {
        expanded.toggle()
        historyButton.title = expanded ? "收起历史版本 ⌃" : "历史版本 ⌄"
        renderLog()
    }

    private func renderLog() {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 3
        style.paragraphSpacing = 8
        style.headIndent = 17
        style.tabStops = [NSTextTab(textAlignment: .left, location: style.headIndent)]
        let text = NSMutableAttributedString()
        for note in notes {
            text.append(NSAttributedString(string: "•\t", attributes: [
                .font: NSFont.systemFont(ofSize: 16), .foregroundColor: NSColor.controlAccentColor,
                .paragraphStyle: style
            ]))
            text.append(NSAttributedString(string: note + "\n", attributes: [
                .font: NSFont.systemFont(ofSize: 13.5), .foregroundColor: NSColor.labelColor, .paragraphStyle: style
            ]))
        }
        let anchor = text.length
        if expanded {
            text.append(NSAttributedString(string: history, attributes: [
                .font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor.secondaryLabelColor,
            ]))
        }
        log.textStorage?.setAttributedString(text)
        // Bring the beginning of the history into view, even if the current notes fill the viewport.
        if expanded, let layout = log.layoutManager {
            let glyph = layout.glyphIndexForCharacter(at: anchor)
            let line = layout.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
            log.scroll(NSPoint(x: 0, y: line.minY))
        } else {
            log.scroll(.zero)
        }
    }
}
