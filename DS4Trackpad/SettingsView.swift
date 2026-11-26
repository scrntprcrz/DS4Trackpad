import SwiftUI
import AppKit
import ServiceManagement

struct SettingsView: View {
    @ObservedObject var preferences: Preferences
    @ObservedObject var service: DualShockService
    @State private var loginEnabled = false
    @State private var loginMessage = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            group("Controller") {
                HStack {
                    Circle().fill(service.isRunning ? Color.green : Color.secondary).frame(width: 8, height: 8)
                    Text(service.status).font(.subheadline).lineLimit(1).truncationMode(.tail).help(service.status)
                    Spacer(minLength: 4)
                    Button(service.isRunning ? "Stop" : "Start") { service.toggle() }
                }
                HStack {
                    Picker("DualShock 4", selection: Binding(get: { service.selectedID }, set: service.select)) {
                        Text(service.controllers.isEmpty ? "No controllers connected" : "Select controller").tag("")
                        ForEach(service.controllers) { controller in
                            Text(controller.name).tag(controller.id)
                        }
                    }
                    .disabled(service.controllers.isEmpty)
                    Button { service.refreshControllers() } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .help("Refresh connected controllers")
                }
            }
            Divider()
            HStack(alignment: .top, spacing: 22) {
                group("Pointer & scrolling") {
                    slider("Pointer speed", value: $preferences.sensitivity, range: 0.2...5)
                    Toggle("Pointer acceleration", isOn: $preferences.pointerAcceleration)
                    Toggle("Reverse (180°)", isOn: $preferences.reverse)
                    Toggle("Tap to click", isOn: $preferences.tapToClick)
                    Toggle("Two-finger right click", isOn: $preferences.twoFingerClick)
                        .disabled(preferences.smartZoom)
                    Toggle("Enable two-finger scroll", isOn: $preferences.scrollEnabled)
                    slider("Scroll speed", value: $preferences.scrollSensitivity, range: 0.1...3)
                        .disabled(!preferences.scrollEnabled)
                    Toggle("Natural scrolling", isOn: $preferences.naturalScroll)
                        .disabled(!preferences.scrollEnabled)
                    Toggle("Momentum scrolling", isOn: $preferences.momentumScroll)
                        .disabled(!preferences.scrollEnabled)
                    Toggle("Lock scroll axis", isOn: $preferences.axisLock)
                        .disabled(!preferences.scrollEnabled)
                }
                group("Gestures") {
                    Toggle("Pinch to zoom", isOn: $preferences.zoomEnabled)
                    Toggle("Two-finger rotation", isOn: $preferences.rotationEnabled)
                    Toggle("Two-finger double tap", isOn: $preferences.smartZoom)
                    Toggle("Two-finger swipe actions", isOn: $preferences.swipeEnabled)
                        .disabled(preferences.scrollEnabled)
                    Toggle("Experimental native gestures", isOn: $preferences.nativeGestures)
                    Toggle("Controller LED feedback", isOn: $preferences.lightbarFeedback)
                    Toggle("Menu bar color feedback", isOn: $preferences.menuFeedback)
                    Text("Blue: idle · Green: pointer · Yellow: click · Orange: right click · Red: drag · Cyan: scroll · Purple: zoom · Pink: rotation · White: swipe.")
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    Text("Default: keyboard zoom (Command +/−). Rotation uses Command L/R; double tap resets zoom. Native mode is experimental and app-dependent.")
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    Text("With scrolling off: swipe sideways for Back/Forward, or up/down for Mission Control/App Exposé (system shortcuts).")
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            Text("Tap: left click · OPTIONS: right click · Press, hold and move: drag")
                .font(.caption).foregroundStyle(.secondary)
            Divider()
            group("Startup") {
                Toggle("Start touchpad when app opens", isOn: $preferences.startAutomatically)
                Toggle("Launch at login", isOn: Binding(get: { loginEnabled }, set: setLoginEnabled))
                Text(loginMessage.isEmpty ? "Runs in the menu bar without a Dock icon." : loginMessage)
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1).help(loginMessage)
            }
            Divider()
            group("Permissions") {
                permissionRow("Accessibility", granted: service.accessibilityGranted, request: service.requestAccessibility, pane: "Privacy_Accessibility")
                permissionRow("Input Monitoring", granted: service.inputMonitoringGranted, request: service.requestInputMonitoring, pane: "Privacy_ListenEvent")
                HStack {
                    Button("Show app in Finder") { NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL]) }
                    Spacer()
                    Button("Refresh") { service.refreshPermissions(); service.refreshControllers() }
                }
                Text("If the app is missing from the list, add DS4Trackpad.app using +, then quit and reopen it.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .environment(\.locale, Locale(identifier: "en_US"))
        .padding(20)
        .frame(width: 760)
        .fixedSize(horizontal: true, vertical: true)
        .onAppear { refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in refresh() }
    }

    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func permissionRow(_ title: String, granted: Bool, request: @escaping () -> Void, pane: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: granted ? "checkmark.circle.fill" : "exclamationmark.circle")
                .foregroundStyle(granted ? Color.green : Color.orange)
            Text(title)
            Spacer()
            Text(granted ? "Granted" : "Not granted").font(.caption).foregroundStyle(.secondary)
            Button("Request", action: request).disabled(granted)
            Button("Open Settings") { openPrivacy(pane) }
        }
    }

    private func slider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        HStack {
            Text(title).frame(width: 110, alignment: .leading)
            Slider(value: value, in: range, step: 0.1)
            Text(value.wrappedValue, format: .number.locale(Locale(identifier: "en_US")).precision(.fractionLength(1)))
                .monospacedDigit().frame(width: 35, alignment: .trailing)
        }
    }

    private func refresh() {
        refreshLogin()
        service.refreshPermissions()
        service.discover()
    }

    private func refreshLogin() {
        let status = SMAppService.mainApp.status
        loginEnabled = status == .enabled || status == .requiresApproval
        loginMessage = status == .requiresApproval ? "Approve DS4Trackpad in General → Login Items." : ""
    }

    private func setLoginEnabled(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
            refreshLogin()
        } catch {
            refreshLogin()
            loginMessage = "Login item update failed (\((error as NSError).code))."
        }
    }

    private func openPrivacy(_ pane: String) {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") else { return }
        NSWorkspace.shared.open(url)
    }
}
