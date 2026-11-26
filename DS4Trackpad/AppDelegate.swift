import AppKit
import SwiftUI
import Combine

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let preferences = Preferences()
    private lazy var service = DualShockService(preferences: preferences)
    private var statusItem: NSStatusItem?
    private var settingsWindow: NSWindow?
    private var toggleItem: NSMenuItem?
    private var statusLabel: NSMenuItem?
    private var subscriptions = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        setupStatusItem()
        Publishers.CombineLatest3(service.$isRunning, service.$activity, preferences.$menuFeedback)
            .sink { [weak self] running, activity, enabled in
                self?.updateIcon(running: running, activity: activity, feedback: enabled)
            }.store(in: &subscriptions)
        service.$status.sink { [weak self] status in self?.statusLabel?.title = status; self?.statusItem?.button?.toolTip = status }.store(in: &subscriptions)
        if preferences.startAutomatically { service.start() }
        else { service.discover() }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationWillTerminate(_ notification: Notification) { service.shutdown() }

    func windowWillClose(_ notification: Notification) {
        if let window = notification.object as? NSWindow, window === settingsWindow {
            settingsWindow = nil
        }
    }

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem = item
        let menu = NSMenu()
        menu.autoenablesItems = false
        let status = NSMenuItem(title: "Stopped", action: nil, keyEquivalent: "")
        status.isEnabled = false
        statusLabel = status
        menu.addItem(status)
        menu.addItem(.separator())
        let toggle = NSMenuItem(title: "Start", action: #selector(toggleService), keyEquivalent: "")
        toggle.target = self
        toggleItem = toggle
        menu.addItem(toggle)
        let settings = NSMenuItem(title: "Settings…", action: #selector(showSettings), keyEquivalent: "")
        settings.target = self
        menu.addItem(settings)
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit", action: #selector(quitApp), keyEquivalent: "")
        quit.target = self
        menu.addItem(quit)
        item.menu = menu
        updateIcon(running: false)
    }

    private func updateIcon(running: Bool, activity: GestureActivity = .idle, feedback: Bool = false) {
        var image = NSImage(systemSymbolName: running ? "gamecontroller.fill" : "gamecontroller", accessibilityDescription: "DS4Trackpad")
        if running && feedback {
            let (r, g, b) = activity.rgb
            let color = activity == .idle ? NSColor.systemBlue : NSColor(srgbRed: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: 1)
            if let colored = image?.withSymbolConfiguration(NSImage.SymbolConfiguration(paletteColors: [color])) {
                image = colored
                image?.isTemplate = false
            }
        } else { image?.isTemplate = true }
        statusItem?.button?.image = image
        toggleItem?.title = running ? "Stop" : "Start"
    }

    @objc private func toggleService() { service.toggle() }

    @objc private func showSettings() {
        if settingsWindow == nil {
            let controller = NSHostingController(rootView: SettingsView(preferences: preferences, service: service))
            let window = NSWindow(contentViewController: controller)
            window.title = "DS4Trackpad Settings"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.delegate = self
            let size = controller.sizeThatFits(in: NSSize(width: 760, height: 1000))
            window.setContentSize(size)
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    @objc private func quitApp() { NSApp.terminate(nil) }
}
