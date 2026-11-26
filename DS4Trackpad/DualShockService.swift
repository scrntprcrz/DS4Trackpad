import Foundation
import IOKit
import IOKit.hid
import CoreGraphics
import Combine

struct ControllerChoice: Identifiable, Equatable {
    let id: String
    let name: String
}

final class DualShockService: ObservableObject {
    @Published private(set) var activity = GestureActivity.idle
    private let preferences: Preferences
    private var feedbackTimer: Timer?
    private var lastActivityTime: TimeInterval = 0
    private var lastLED: GestureActivity?
    private var ledInFlight = false
    private var ledFailed = false
    private var ledWasEnabled = false
    private var feedbackGeneration = 0
    private let ledQueue = DispatchQueue(label: "DS4Trackpad.Lightbar", qos: .utility)

    @Published private(set) var isRunning = false
    @Published private(set) var status = "Stopped"
    @Published private(set) var controllers: [ControllerChoice] = []
    @Published private(set) var selectedID = ""
    @Published private(set) var accessibilityGranted = false
    @Published private(set) var inputMonitoringGranted = false

    private var manager: IOHIDManager?
    private var devices: [String: IOHIDDevice] = [:]
    private var preferredID: String?
    private var discoveryError: String?
    private let touchpad: TouchpadController
    private let mode = CFRunLoopMode.commonModes.rawValue

    init(preferences: Preferences) {
        self.preferences = preferences
        touchpad = TouchpadController(preferences: preferences)
        touchpad.onActivity = { [weak self] activity in self?.recordActivity(activity) }
    }

    private func recordActivity(_ newActivity: GestureActivity) {
        guard isRunning else { return }
        lastActivityTime = ProcessInfo.processInfo.systemUptime
        if activity != newActivity { activity = newActivity }
    }

    private func resetFeedback() {
        feedbackGeneration += 1
        lastLED = nil
        ledFailed = false
        lastActivityTime = 0
        if activity != .idle { activity = .idle }
    }

    private func startFeedback() {
        feedbackTimer?.invalidate()
        resetFeedback()
        let timer = Timer(timeInterval: 0.06, repeats: true) { [weak self] _ in self?.updateFeedback() }
        feedbackTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func updateFeedback() {
        guard isRunning else { return }
        if activity != .idle, ProcessInfo.processInfo.systemUptime - lastActivityTime > 0.28 { activity = .idle }
        if preferences.lightbarFeedback != ledWasEnabled {
            ledWasEnabled = preferences.lightbarFeedback
            lastLED = nil
            ledFailed = false
        }
        guard preferences.lightbarFeedback, !ledFailed, !ledInFlight, lastLED != activity,
              let device = devices[selectedID] else { return }
        sendLightbar(activity, device: device)
    }

    private func sendLightbar(_ value: GestureActivity, device: IOHIDDevice) {
        let transport = stringProperty(device, kIOHIDTransportKey)?.lowercased()
        guard transport == "bluetooth" || transport == "usb" else { return }
        let bytes = LightbarReport.encode(activity: value, bluetooth: transport == "bluetooth")
        let generation = feedbackGeneration
        ledInFlight = true
        ledQueue.async { [weak self] in
            let result = bytes.withUnsafeBufferPointer { buffer in
                IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, CFIndex(bytes[0]), buffer.baseAddress!, buffer.count)
            }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.ledInFlight = false
                guard self.feedbackGeneration == generation else { return }
                if result == kIOReturnSuccess { self.lastLED = value }
                else {
                    self.ledFailed = true
                    print("Controller LED output failed: \(result)")
                }
            }
        }
    }

    func refreshPermissions() {
        accessibilityGranted = CGPreflightPostEventAccess()
        inputMonitoringGranted = IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted
    }

    func requestAccessibility() {
        _ = CGRequestPostEventAccess()
        refreshPermissions()
    }

    func requestInputMonitoring() {
        _ = IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
        refreshPermissions()
    }

    func start() {
        guard !isRunning else { return }
        refreshPermissions()
        if !inputMonitoringGranted { requestInputMonitoring() }
        if !accessibilityGranted { requestAccessibility() }
        discover()
        guard accessibilityGranted else {
            status = "Accessibility permission required"
            return
        }
        guard manager != nil else {
            status = discoveryError ?? "HID unavailable"
            return
        }
        isRunning = true
        startFeedback()
        touchpad.reset()
        activateSelection()
    }

    func stop(restoreLED: Bool = true) {
        feedbackTimer?.invalidate()
        feedbackTimer = nil
        if restoreLED, preferences.lightbarFeedback, !ledInFlight, !ledFailed, lastLED != nil, let device = devices[selectedID] {
            sendLightbar(.idle, device: device)
        }
        resetFeedback()
        touchpad.reset()
        isRunning = false
        status = "Stopped"
    }

    func shutdown() {
        stop(restoreLED: false)
        if let manager {
            IOHIDManagerUnscheduleFromRunLoop(manager, CFRunLoopGetMain(), mode)
            IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        }
        manager = nil
        devices.removeAll()
        controllers = []
        selectedID = ""
    }

    func toggle() { isRunning ? stop() : start() }

    func discover() {
        refreshPermissions()
        guard manager == nil else { return }
        let hid = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        let matching: [[String: Any]] = [0x05C4, 0x09CC].map { product in
            [kIOHIDVendorIDKey: 0x054C, kIOHIDProductIDKey: product]
        }
        IOHIDManagerSetDeviceMatchingMultiple(hid, matching as CFArray)
        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(hid, { context, result, _, device in
            guard let context else { return }
            let service = Unmanaged<DualShockService>.fromOpaque(context).takeUnretainedValue()
            if result == kIOReturnSuccess { service.connect(device) }
            else { service.handleDiscoveryError(result) }
        }, context)
        IOHIDManagerRegisterDeviceRemovalCallback(hid, { context, _, _, device in
            guard let context else { return }
            Unmanaged<DualShockService>.fromOpaque(context).takeUnretainedValue().disconnect(device)
        }, context)
        IOHIDManagerRegisterInputReportCallback(hid, { context, result, sender, _, id, report, length in
            guard let context, result == kIOReturnSuccess, length > 0, length <= 128 else { return }
            let service = Unmanaged<DualShockService>.fromOpaque(context).takeUnretainedValue()
            service.receive(sender: sender, id: id, bytes: Array(UnsafeBufferPointer(start: report, count: length)))
        }, context)
        let result = IOHIDManagerOpen(hid, IOOptionBits(kIOHIDOptionsTypeNone))
        guard result == kIOReturnSuccess else {
            IOHIDManagerClose(hid, IOOptionBits(kIOHIDOptionsTypeNone))
            handleDiscoveryError(result)
            return
        }
        manager = hid
        discoveryError = nil
        IOHIDManagerScheduleWithRunLoop(hid, CFRunLoopGetMain(), mode)
        if status.hasPrefix("HID error") { status = "Stopped" }
    }

    func refreshControllers() {
        let wasRunning = isRunning
        let selection = selectedID.isEmpty ? preferredID : selectedID
        shutdown()
        preferredID = selection
        if wasRunning { start() }
        else { discover() }
    }

    func select(_ id: String) {
        guard devices[id] != nil, selectedID != id else { return }
        preferredID = id
        resetFeedback()
        selectedID = id
        touchpad.reset()
        activateSelection()
    }

    private func handleDiscoveryError(_ result: IOReturn) {
        discoveryError = "HID error: \(result). Check permissions."
        if controllers.isEmpty { status = discoveryError ?? "HID unavailable" }
    }

    private func stringProperty(_ device: IOHIDDevice, _ key: String) -> String? {
        guard let value = IOHIDDeviceGetProperty(device, key as CFString) as? String, !value.isEmpty else { return nil }
        return value
    }

    private func deviceID(_ device: IOHIDDevice) -> String {
        let service = IOHIDDeviceGetService(device)
        var registryID: UInt64 = 0
        if service != 0, IORegistryEntryGetRegistryEntryID(service, &registryID) == kIOReturnSuccess {
            return String(registryID, radix: 16, uppercase: true)
        }
        return String(UInt(bitPattern: Unmanaged.passUnretained(device).toOpaque()), radix: 16, uppercase: true)
    }

    private func connect(_ device: IOHIDDevice) {
        let usage = IOHIDDeviceGetProperty(device, kIOHIDPrimaryUsageKey as CFString) as? NSNumber
        let page = IOHIDDeviceGetProperty(device, kIOHIDPrimaryUsagePageKey as CFString) as? NSNumber
        if let page, page.intValue == 1, let usage, ![4, 5, 8, 0].contains(usage.intValue) { return }
        let id = deviceID(device)
        guard devices[id] == nil else { return }
        let transport = stringProperty(device, kIOHIDTransportKey) ?? "HID"
        let serial = stringProperty(device, kIOHIDSerialNumberKey)
        let suffix = serial.map { String($0.suffix(8)) } ?? id
        devices[id] = device
        controllers.append(ControllerChoice(id: id, name: "DS4 · \(transport) · \(suffix)" + (serial == nil ? "" : " [\(id.suffix(4))]")))
        if preferredID == id || (selectedID.isEmpty && preferredID == nil) {
            selectedID = id
            resetFeedback()
            touchpad.reset()
            activateSelection()
        }
    }

    private func activateSelection() {
        guard isRunning else { return }
        guard let device = devices[selectedID] else {
            status = "Select a connected DualShock 4"
            return
        }
        status = "Connected · waiting for touch reports"
        if stringProperty(device, kIOHIDTransportKey)?.lowercased() == "bluetooth" {
            requestFeatureReport(device, id: 0x02, size: 64)
            requestFeatureReport(device, id: 0x05, size: 64)
        }
    }

    private func requestFeatureReport(_ device: IOHIDDevice, id: UInt8, size: Int) {
        var bytes = [UInt8](repeating: 0, count: size)
        bytes[0] = id
        var length = bytes.count
        _ = IOHIDDeviceGetReport(device, kIOHIDReportTypeFeature, CFIndex(id), &bytes, &length)
    }

    private func disconnect(_ device: IOHIDDevice) {
        let id = devices.first(where: { CFEqual($0.value, device) })?.key ?? deviceID(device)
        devices.removeValue(forKey: id)
        controllers.removeAll { $0.id == id }
        guard selectedID == id else { return }
        selectedID = ""
        resetFeedback()
        preferredID = id
        touchpad.reset()
        if isRunning { status = "Controller disconnected · select another" }
    }

    private func receive(sender: UnsafeMutableRawPointer?, id: UInt32, bytes: [UInt8]) {
        guard isRunning, let device = devices[selectedID], sender == Unmanaged.passUnretained(device).toOpaque(), let report = TouchReport.decode(id: id, bytes: bytes) else { return }
        if status != "DualShock 4 · active" { status = "DualShock 4 · active" }
        touchpad.update(report)
    }
}
