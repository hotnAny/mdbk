import AppKit
import UniformTypeIdentifiers

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var windowController: MainWindowController?
    /// URLs handed over by Finder or `open` before launch finished.
    private var pendingURLs: [URL] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = MainMenu.build()
        let wc = MainWindowController()
        wc.showWindow(nil)
        windowController = wc
        NSApp.activate(ignoringOtherApps: true)

        // Open the default vault first, so a launch file inside it shows in the tree.
        // MDBK_VAULT overrides it for one launch without changing the saved setting
        // (used for test snapshots).
        let override = ProcessInfo.processInfo.environment["MDBK_VAULT"].map { URL(fileURLWithPath: $0) }
        if let vault = override ?? Preferences.defaultVault, FileManager.default.fileExists(atPath: vault.path) {
            wc.openVault(vault)
        } else if pendingURLs.isEmpty {
            DispatchQueue.main.async { self.chooseDefaultVault() }
        }
        if let url = pendingURLs.last { wc.open(url) }
        pendingURLs = []
        scheduleSnapshotIfRequested()
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        guard let wc = windowController else { pendingURLs += urls; return }
        if let url = urls.last { wc.open(url) }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationWillTerminate(_ notification: Notification) { windowController?.saveNow() }

    // MARK: choosing folders and files

    /// First launch: ask for the folder to open by default (spec §5.1).
    private func chooseDefaultVault() {
        let panel = NSOpenPanel()
        panel.message = "Choose a folder of notes to open by default"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = "Open"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        Preferences.defaultVault = url
        windowController?.openVault(url)
    }

    /// File > Open: a folder becomes the vault, a Markdown file opens on its own.
    @objc func openDocument(_ sender: Any?) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.allowedContentTypes = FileStore.markdownExtensions.compactMap { UTType(filenameExtension: $0) }
        guard panel.runModal() == .OK, let url = panel.url else { return }
        windowController?.open(url)
    }

    // MARK: development aid

    /// If MDBK_SNAPSHOT=/path.png is set, writes a PNG of the window 1.5 s after launch,
    /// optionally forcing MDBK_APPEARANCE=light|dark. Used to check layout without
    /// Screen Recording permission.
    private func scheduleSnapshotIfRequested() {
        let env = ProcessInfo.processInfo.environment
        guard let path = env["MDBK_SNAPSHOT"] else { return }
        switch env["MDBK_APPEARANCE"] {
        case "light": NSApp.appearance = NSAppearance(named: .aqua)
        case "dark": NSApp.appearance = NSAppearance(named: .darkAqua)
        default: break
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            // Ask the window server for the window as composited on screen; view-level
            // capture (cacheDisplay) leaves out the sidebar's rows.
            guard let window = self.windowController?.window,
                  let image = CGWindowListCreateImage(.null, .optionIncludingWindow,
                                                      CGWindowID(window.windowNumber), [.boundsIgnoreFraming])
            else { NSLog("mdbk: snapshot failed"); return }
            let rep = NSBitmapImageRep(cgImage: image)
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
        }
    }
}
