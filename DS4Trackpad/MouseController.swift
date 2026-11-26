import AppKit
import CoreGraphics

final class MouseController {
    private let source = CGEventSource(stateID: .hidSystemState)
    private let preferences: Preferences
    var onActivity: ((GestureActivity) -> Void)?
    private var lastMoveTime: TimeInterval = 0
    private var button: CGMouseButton?
    private var clickCount: Int64 = 1
    private var lastClickTime: TimeInterval = -.infinity
    private var lastClickPosition = CGPoint.zero
    private var lastButton: CGMouseButton?
    private var dragged = false
    private var scrollRemainder = CGPoint.zero
    private var scrolling = false
    private var scrollVelocity = CGPoint.zero
    private var lastScrollTime: TimeInterval = 0
    private var momentumTimer: Timer?
    private var momentumRemainder = CGPoint.zero
    private var zoomAccumulator: CGFloat = 0
    private var rotationAccumulator: CGFloat = 0
    private var nativeZoomActive = false
    private var nativeRotationActive = false

    init(preferences: Preferences) { self.preferences = preferences }

    private var displays: [CGRect] { NSScreen.screens.compactMap { screen in
        guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return nil }
        return CGDisplayBounds(CGDirectDisplayID(number.uint32Value))
    } }

    private var position: CGPoint { PointerMotion.bounded(CGEvent(source: nil)?.location ?? .zero, in: displays) }

    func resetPointerTiming() { lastMoveTime = 0 }

    func move(dx: CGFloat, dy: CGFloat) {
        guard dx != 0 || dy != 0 else { return }
        let screens = displays
        let current = PointerMotion.bounded(CGEvent(source: nil)?.location ?? .zero, in: screens)
        let now = ProcessInfo.processInfo.systemUptime
        let interval = lastMoveTime == 0 ? 0.016 : now - lastMoveTime
        lastMoveTime = now
        let delta = CGPoint(x: dx, y: dy)
        let gain = preferences.pointerAcceleration ? PointerMotion.gain(delta: delta, interval: interval) : 1
        let scale = CGFloat(preferences.sensitivity) * gain
        let target = PointerMotion.target(from: current, delta: CGPoint(x: dx * scale, y: dy * scale), displays: screens)
        onActivity?(button == nil ? .pointer : .drag)
        guard target != current else { return }
        let type: CGEventType
        switch button {
        case .left: type = .leftMouseDragged
        case .right: type = .rightMouseDragged
        default: type = .mouseMoved
        }
        if button != nil { dragged = true }
        post(type, button ?? .left, target, delta: CGPoint(x: target.x - current.x, y: target.y - current.y))
    }

    func scroll(dx: CGFloat, dy: CGFloat) {
        let scale = CGFloat(preferences.scrollSensitivity) * (preferences.naturalScroll ? 1 : -1)
        let now = ProcessInfo.processInfo.systemUptime
        let dt = now - lastScrollTime
        if dt > 0.001 && dt < 0.08 {
            scrollVelocity.x = scrollVelocity.x * 0.55 + dx * scale / CGFloat(dt) * 0.45
            scrollVelocity.y = scrollVelocity.y * 0.55 + dy * scale / CGFloat(dt) * 0.45
        } else if dt >= 0.08 { scrollVelocity = .zero }
        lastScrollTime = now
        scrollRemainder.x += dx * scale
        scrollRemainder.y += dy * scale
        let x = Int32(scrollRemainder.x)
        let y = Int32(scrollRemainder.y)
        scrollRemainder.x -= CGFloat(x)
        scrollRemainder.y -= CGFloat(y)
        guard x != 0 || y != 0 else { return }
        postScroll(x: x, y: y, phase: scrolling ? 2 : 1)
        scrolling = true
    }

    private func postScroll(x: Int32, y: Int32, phase: Int64, momentum: Int64 = 0) {
        guard let event = CGEvent(scrollWheelEvent2Source: source, units: .pixel, wheelCount: 2, wheel1: y, wheel2: x, wheel3: 0) else { return }
        if x != 0 || y != 0 { onActivity?(.scroll) }
        event.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
        event.setIntegerValueField(.scrollWheelEventScrollPhase, value: phase)
        event.setIntegerValueField(.scrollWheelEventMomentumPhase, value: momentum)
        event.post(tap: .cghidEventTap)
    }

    func clearScroll(allowMomentum: Bool = false) {
        let canContinue = scrolling && allowMomentum && preferences.momentumScroll && preferences.scrollEnabled && ProcessInfo.processInfo.systemUptime - lastScrollTime < 0.08 && hypot(scrollVelocity.x, scrollVelocity.y) > 100
        if scrolling { postScroll(x: 0, y: 0, phase: 4) }
        scrolling = false
        scrollRemainder = .zero
        if canContinue { startMomentum() }
        else { stopMomentum(); scrollVelocity = .zero }
        lastScrollTime = 0
    }

    private func startMomentum() {
        stopMomentum()
        momentumRemainder = .zero
        postScroll(x: 0, y: 0, phase: 0, momentum: 1)
        let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in self?.tickMomentum() }
        momentumTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func tickMomentum() {
        guard preferences.scrollEnabled, preferences.momentumScroll, hypot(scrollVelocity.x, scrollVelocity.y) > 20 else { stopMomentum(); return }
        momentumRemainder.x += scrollVelocity.x / 60
        momentumRemainder.y += scrollVelocity.y / 60
        let x = Int32(momentumRemainder.x), y = Int32(momentumRemainder.y)
        momentumRemainder.x -= CGFloat(x)
        momentumRemainder.y -= CGFloat(y)
        if x != 0 || y != 0 { postScroll(x: x, y: y, phase: 0, momentum: 2) }
        scrollVelocity.x *= 0.87
        scrollVelocity.y *= 0.87
    }

    private func stopMomentum() {
        guard let timer = momentumTimer else { return }
        timer.invalidate()
        momentumTimer = nil
        postScroll(x: 0, y: 0, phase: 0, momentum: 3)
    }

    func beginTransform() {
        endTransform()
    }

    func transform(zoom: CGFloat, rotation: CGFloat) {
        if zoom != 0 || rotation != 0 { onActivity?(abs(zoom) * 100 >= abs(rotation) ? .zoom : .rotation) }
        if preferences.nativeGestures {
            if zoom != 0 {
                if !nativeZoomActive { nativeZoomActive = gesture(subtype: 8, field: 0x71, value: 0, phase: 1) }
                if nativeZoomActive {
                    _ = gesture(subtype: 8, field: 0x71, value: Double(exp(zoom) - 1), phase: 2)
                } else { shortcutZoom(zoom) }
            }
            if rotation != 0 {
                if !nativeRotationActive { nativeRotationActive = gesture(subtype: 5, field: 0x72, value: 0, phase: 1) }
                if nativeRotationActive { _ = gesture(subtype: 5, field: 0x72, value: Double(rotation), phase: 2) }
            }
        } else {
            shortcutZoom(zoom)
            rotationAccumulator += rotation
            if abs(rotationAccumulator) >= 45 {
                key(rotationAccumulator > 0 ? 37 : 15, flags: .maskCommand)
                rotationAccumulator = 0
            }
        }
    }

    func endTransform() {
        if nativeZoomActive { _ = gesture(subtype: 8, field: 0x71, value: 0, phase: 4) }
        if nativeRotationActive { _ = gesture(subtype: 5, field: 0x72, value: 0, phase: 4) }
        nativeZoomActive = false
        nativeRotationActive = false
        zoomAccumulator = 0
        rotationAccumulator = 0
    }

    private func shortcutZoom(_ amount: CGFloat) {
        zoomAccumulator += amount
        while abs(zoomAccumulator) >= 0.12 {
            let increase = zoomAccumulator > 0
            key(increase ? 24 : 27, flags: .maskCommand)
            zoomAccumulator += increase ? -0.12 : 0.12
        }
    }

    func smartZoom() {
        onActivity?(.zoom)
        if preferences.nativeGestures, gesture(subtype: 0x16, field: nil, value: 0, phase: 1) {
            _ = gesture(subtype: 0x16, field: nil, value: 0, phase: 4)
        } else { key(29, flags: .maskCommand) }
    }

    func navigate(forward: Bool) { onActivity?(.swipe); key(forward ? 30 : 33, flags: .maskCommand) }
    func desktopGesture(up: Bool) { onActivity?(.swipe); key(up ? 126 : 125, flags: .maskControl) }

    private func key(_ code: CGKeyCode, flags: CGEventFlags) {
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down)
            event?.flags = flags
            event?.post(tap: .cghidEventTap)
        }
    }

    private func gesture(subtype: Int64, field: UInt32?, value: Double, phase: Int64) -> Bool {
        guard let event = CGEvent(source: source),
              let type = CGEventType(rawValue: 29),
              let subtypeField = CGEventField(rawValue: 0x6e),
              let phaseField = CGEventField(rawValue: 0x84) else { return false }
        event.type = type
        event.location = position
        event.setIntegerValueField(subtypeField, value: subtype)
        event.setIntegerValueField(phaseField, value: phase)
        if let field, let valueField = CGEventField(rawValue: field) {
            event.setDoubleValueField(valueField, value: value)
        }
        guard let appEvent = NSEvent(cgEvent: event) else { return false }
        switch subtype {
        case 8: guard appEvent.type == .magnify else { return false }
        case 5: guard appEvent.type == .rotate else { return false }
        case 0x16: guard appEvent.type == .smartMagnify else { return false }
        default: return false
        }
        event.post(tap: .cghidEventTap)
        return true
    }

    func press(right: Bool) {
        guard button == nil else { return }
        let selected: CGMouseButton = right ? .right : .left
        let now = ProcessInfo.processInfo.systemUptime
        let current = position
        let distance = hypot(current.x - lastClickPosition.x, current.y - lastClickPosition.y)
        clickCount = lastButton == selected && now - lastClickTime <= NSEvent.doubleClickInterval && distance <= 5 ? min(clickCount + 1, 3) : 1
        button = selected
        onActivity?(right ? .rightClick : .click)
        dragged = false
        post(right ? .rightMouseDown : .leftMouseDown, selected, current)
    }

    func release() {
        guard let button else { return }
        let current = position
        post(button == .right ? .rightMouseUp : .leftMouseUp, button, current)
        lastClickTime = dragged ? -.infinity : ProcessInfo.processInfo.systemUptime
        lastClickPosition = current
        lastButton = button
        self.button = nil
    }

    func click(right: Bool) { press(right: right); release() }

    private func post(_ type: CGEventType, _ button: CGMouseButton, _ point: CGPoint, delta: CGPoint? = nil) {
        let event = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: button)
        if let delta {
            event?.setIntegerValueField(.mouseEventDeltaX, value: Int64(delta.x.rounded()))
            event?.setIntegerValueField(.mouseEventDeltaY, value: Int64(delta.y.rounded()))
        }
        if type != .mouseMoved { event?.setIntegerValueField(.mouseEventClickState, value: clickCount) }
        event?.post(tap: .cghidEventTap)
    }
}
