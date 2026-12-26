import AppKit

final class InstallerDropView: NSView {
    var onDrop: ((URL) -> Void)?
    var acceptsInstaller = true
    private var highlighted = false {
        didSet { needsDisplay = true }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        registerForDraggedTypes([.fileURL])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Use init(frame:)") }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let outline = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 9, yRadius: 9)
        outline.lineWidth = highlighted ? 2 : 1
        if highlighted {
            NSColor.controlAccentColor.withAlphaComponent(0.08).setFill()
            outline.fill()
            NSColor.controlAccentColor.setStroke()
        } else {
            outline.setLineDash([4, 3], count: 2, phase: 0)
            NSColor.separatorColor.setStroke()
        }
        outline.stroke()
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        highlighted = droppedInstaller(sender) != nil
        return highlighted ? .copy : []
    }

    override func draggingExited(_ sender: NSDraggingInfo?) { highlighted = false }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        highlighted = false
        guard let selected = droppedInstaller(sender) else { return false }
        onDrop?(selected)
        return true
    }

    private func droppedInstaller(_ sender: NSDraggingInfo) -> URL? {
        guard acceptsInstaller,
              let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self],
                                                               options: [.urlReadingFileURLsOnly: true]) as? [URL],
              urls.count == 1, let url = urls.first, url.pathExtension.lowercased() == "exe" else { return nil }
        return url
    }
}
