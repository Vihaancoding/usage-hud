import AppKit
import SwiftUI
import ServiceManagement
import Carbon.HIToolbox

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let model = HUDModel()
    private let hotkey = Hotkey()
    private let escKey = Hotkey()
    private var statusItem: NSStatusItem?
    private var panel: HUDPanel?
    private var clickMonitor: Any?
    private var hotkeyOK = false
    private var diagWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        hotkeyOK = hotkey.register { [weak self] in self?.toggle() }
        buildMenu(hotkeyOK: hotkeyOK)
        if ProcessInfo.processInfo.environment["USAGEHUD_SHOW_ON_LAUNCH"] == "1" { show() }
    }

    private func buildMenu(hotkeyOK: Bool) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "gauge.with.dots.needle.50percent",
                                     accessibilityDescription: "Usage HUD")
        let menu = NSMenu()
        menu.addItem(withTitle: "Show HUD  ⌥U", action: #selector(showAction), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Refresh", action: #selector(refreshAction), keyEquivalent: "").target = self
        if !hotkeyOK {
            let m = menu.addItem(withTitle: "Hotkey ⌥U unavailable", action: nil, keyEquivalent: "")
            m.isEnabled = false
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: "Diagnostics…", action: #selector(diagnosticsAction), keyEquivalent: "").target = self
        let login = menu.addItem(withTitle: "Launch at Login", action: #selector(loginAction(_:)), keyEquivalent: "")
        login.target = self
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = menu
        statusItem = item
    }

    @objc private func showAction() { show() }
    @objc private func refreshAction() { model.refresh() }

    // Only works from the .app bundle, not `swift run`.
    @objc private func loginAction(_ item: NSMenuItem) {
        let svc = SMAppService.mainApp
        do {
            if svc.status == .enabled { try svc.unregister() } else { try svc.register() }
        } catch {
            let a = NSAlert(error: error)
            a.informativeText = "Launch at login needs the bundled app (scripts/bundle.sh). \(error.localizedDescription)"
            a.runModal()
        }
        item.state = svc.status == .enabled ? .on : .off
    }

    @objc private func diagnosticsAction() {
        let view = DiagnosticsView(hotkeyOK: hotkeyOK, lastError: model.error)
        if diagWindow == nil {
            let w = NSWindow(contentViewController: NSHostingController(rootView: view))
            w.title = "Usage HUD Diagnostics"
            w.styleMask = [.titled, .closable]
            w.isReleasedWhenClosed = false
            diagWindow = w
        } else {
            diagWindow?.contentViewController = NSHostingController(rootView: view)
        }
        NSApp.activate()
        diagWindow?.center()
        diagWindow?.makeKeyAndOrderFront(nil)
    }

    private func toggle() { panel?.isVisible == true ? hide() : show() }

    private func show() {
        if panel == nil {
            let p = HUDPanel(content: NSHostingView(rootView: HUDRootView(model: model)))
            p.onDismiss = { [weak self] in self?.hide() }
            panel = p
        }
        guard let panel, !panel.isVisible else { return }
        panel.placeOnMouseScreen()
        // Not key, so typing stays in the frontmost app.
        panel.orderFrontRegardless()
        _ = escKey.register(HotkeySpec(keyCode: UInt32(kVK_Escape), modifiers: 0)) { [weak self] in self?.hide() }
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in self?.hide() }
        }
        model.startWatching()
        model.onShow()
    }

    private func hide() {
        if let m = clickMonitor { NSEvent.removeMonitor(m); clickMonitor = nil }
        escKey.unregister()
        model.stopWatching()
        panel?.orderOut(nil)
    }
}
