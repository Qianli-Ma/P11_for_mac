import AppKit

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let generator = GeneratorWindow()
    app.delegate = generator
    app.setActivationPolicy(.regular)
    app.run()
    withExtendedLifetime(generator) {}
}
