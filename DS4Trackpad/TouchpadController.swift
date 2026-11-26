import Foundation

final class TouchpadController {
    private enum Mode { case idle, pending, pointer, dragPending, drag, pairPending, pairLift, scroll, scrollLift, transform, blocked, navigation }
    private let mouse: MouseController
    var onActivity: ((GestureActivity) -> Void)? {
        get { mouse.onActivity }
        set { mouse.onActivity = newValue }
    }
    private let preferences: Preferences
    private var mode = Mode.idle
    private var previous: [TouchPoint] = []
    private var origin: [TouchPoint] = []
    private var filtered = CGPoint.zero
    private var started: TimeInterval = 0
    private var lastTimestamp: UInt8?
    private var lastSampleTime: TimeInterval = 0
    private var pressed = false
    private var optionsPressed = false
    private var lastPairTap: TimeInterval = -.infinity
    private var scrollAxis = 0
    private var lastReverse: Bool?
    private var pairTapEligible = false
    private var pointerBuffer = CGPoint.zero
    private var pointerBufferTime: TimeInterval = 0

    init(preferences: Preferences) {
        self.preferences = preferences
        mouse = MouseController(preferences: preferences)
    }

    func update(_ report: TouchReport, now: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        if (lastSampleTime > 0 && now - lastSampleTime > 0.5) || lastReverse != preferences.reverse {
            finishGesture()
            mouse.release()
            pressed = false
            optionsPressed = false
            previous = []
            mode = .idle
            lastTimestamp = nil
            lastPairTap = -.infinity
        }
        lastReverse = preferences.reverse
        let buttonChanged = pressed != report.pressed || optionsPressed != report.optionsPressed
        if buttonChanged {
            finishGesture()
            lastPairTap = -.infinity
            mouse.release()
            pressed = report.pressed
            optionsPressed = report.optionsPressed
            if pressed || optionsPressed { mouse.press(right: optionsPressed) }
            mode = pressed && !optionsPressed ? .dragPending : .blocked
            previous = []
            origin = []
        }
        var samples: [TouchSample] = []
        for sample in report.samples {
            if let lastTimestamp {
                let delta = sample.timestamp &- lastTimestamp
                guard delta > 0, delta < 128 else { continue }
            }
            lastTimestamp = sample.timestamp
            samples.append(sample)
        }
        if buttonChanged { samples = Array(samples.suffix(1)) }
        if !samples.isEmpty || buttonChanged { lastSampleTime = now }
        for sample in samples {
            updateTouches(sample.touches.sorted { $0.id < $1.id }, now: now)
        }
    }

    func reset() {
        finishGesture()
        mouse.release()
        previous = []
        origin = []
        mode = .idle
        pressed = false
        optionsPressed = false
        lastTimestamp = nil
        lastSampleTime = 0
        lastPairTap = -.infinity
        lastReverse = nil
    }

    private func finishGesture(allowMomentum: Bool = false) {
        mouse.clearScroll(allowMomentum: allowMomentum)
        mouse.endTransform()
        mouse.resetPointerTiming()
        filtered = .zero
        pointerBuffer = .zero
        pointerBufferTime = 0
        pairTapEligible = false
    }

    private func begin(_ touches: [TouchPoint], now: TimeInterval) {
        origin = touches
        previous = touches
        started = now
        filtered = center(touches)
        scrollAxis = 0
        pairTapEligible = touches.count == 2
    }

    private func updateTouches(_ touches: [TouchPoint], now: TimeInterval) {
        defer { previous = touches }
        if touches.isEmpty {
            if mode == .idle { return }
            if mode == .pending, preferences.tapToClick, now - started <= 0.23 {
                mouse.click(right: false)
            }
            if (mode == .pairPending || mode == .pairLift), pairTapEligible, now - started <= 0.25 { pairTap(now: now) }
            finishGesture(allowMomentum: mode == .scroll || mode == .scrollLift)
            mode = pressed && !optionsPressed ? .dragPending : (optionsPressed ? .blocked : .idle)
            origin = []
            return
        }
        if optionsPressed { return }
        if mode == .blocked || mode == .scrollLift { return }
        if mode == .pairLift {
            if touches.count != 1 || previous.map(\.id) != touches.map(\.id) || distance(center(touches), center(previous)) > 15 || now - started > 0.25 {
                pairTapEligible = false
                mode = .blocked
            }
            return
        }
        if pressed {
            guard touches.count == 1 else { mode = .blocked; return }
            if origin.isEmpty || previous.map(\.id) != touches.map(\.id) {
                begin(touches, now: now)
                mode = .dragPending
                return
            }
            if mode == .dragPending {
                guard now - started >= 0.065, distance(center(touches), center(origin)) >= 22 else { return }
                mode = .drag
                filtered = center(touches)
                return
            }
            if mode == .drag { move(touches, now: now, buffered: false) }
            return
        }
        if mode == .idle {
            mouse.clearScroll()
            begin(touches, now: now)
            mode = touches.count == 1 ? .pending : .pairPending
            return
        }
        if previous.map(\.id) != touches.map(\.id) {
            if previous.count == 1, touches.count == 2, mode == .pending || mode == .pointer {
                finishGesture()
                begin(touches, now: now)
                mode = .pairPending
            } else if previous.count == 2, touches.count == 1, mode == .pairPending, pairTapEligible, now - started <= 0.25 {
                mode = .pairLift
            } else if previous.count == 2, touches.count == 1, mode == .scroll {
                mode = .scrollLift
            } else {
                finishGesture()
                mode = .blocked
            }
            return
        }
        if touches.count == 1 {
            if mode == .pending {
                guard distance(center(touches), center(origin)) >= 12 else { return }
                mode = .pointer
                lastPairTap = -.infinity
                filtered = center(touches)
                return
            }
            if mode == .pointer { move(touches, now: now, buffered: true) }
        } else if touches.count == 2 { updatePair(touches, now: now) }
    }

    private func move(_ touches: [TouchPoint], now: TimeInterval, buffered: Bool) {
        let delta = filteredDelta(center(touches), threshold: 2)
        if buffered {
            if delta.x * pointerBuffer.x < 0 { pointerBuffer.x = 0 }
            if delta.y * pointerBuffer.y < 0 { pointerBuffer.y = 0 }
            if pointerBuffer == .zero { pointerBufferTime = 0 }
            if pointerBufferTime > 0, now - pointerBufferTime >= 0.016 {
                emitMove(pointerBuffer)
                pointerBuffer = .zero
                pointerBufferTime = 0
            }
            if delta != .zero {
                if pointerBufferTime == 0 { pointerBufferTime = now }
                pointerBuffer.x += delta.x
                pointerBuffer.y += delta.y
            }
        } else { emitMove(delta) }
    }

    private func emitMove(_ delta: CGPoint) {
        let direction: CGFloat = preferences.reverse ? -1 : 1
        if delta != .zero { mouse.move(dx: delta.x * direction, dy: delta.y * direction) }
    }

    private func updatePair(_ touches: [TouchPoint], now: TimeInterval) {
        let current = center(touches)
        let base = center(origin)
        let translation = distance(current, base)
        let span = separation(touches)
        let initialSpan = separation(origin)
        let rotation = angleDelta(angle(touches), angle(origin))
        let pinchMotion = abs(span - initialSpan) / 2
        let rotationMotion = abs(rotation) * initialSpan / 2
        if mode == .pairPending {
            if max(translation, pinchMotion, rotationMotion) > 15 { pairTapEligible = false }
            let shape = max(preferences.zoomEnabled ? pinchMotion : 0, preferences.rotationEnabled ? rotationMotion : 0)
            if shape >= 20, shape >= translation * 0.65, initialSpan >= 70 {
                mode = .transform
                lastPairTap = -.infinity
                mouse.beginTransform()
            } else if translation >= 25, translation >= max(pinchMotion, rotationMotion) * 1.3 {
                if preferences.scrollEnabled {
                    mode = .scroll
                    let x = abs(current.x - base.x), y = abs(current.y - base.y)
                    scrollAxis = preferences.axisLock ? (x > y * 1.5 ? 1 : (y > x * 1.5 ? 2 : 0)) : 0
                    filtered = current
                } else if preferences.swipeEnabled { mode = .navigation }
                else { mode = .blocked }
                lastPairTap = -.infinity
            }
        }
        if mode == .scroll {
            guard preferences.scrollEnabled else { finishGesture(); mode = .blocked; return }
            let delta = filteredDelta(current, threshold: 3)
            let direction: CGFloat = preferences.reverse ? -1 : 1
            if delta != .zero {
                mouse.scroll(dx: scrollAxis == 2 ? 0 : delta.x * direction, dy: scrollAxis == 1 ? 0 : delta.y * direction)
            }
        } else if mode == .transform {
            let oldSpan = separation(previous)
            guard oldSpan >= 70, span >= 70 else { return }
            let scale = log(span / oldSpan)
            let turn = angleDelta(angle(touches), angle(previous)) * 180 / .pi
            mouse.transform(zoom: preferences.zoomEnabled ? scale : 0, rotation: preferences.rotationEnabled ? -turn : 0)
        } else if mode == .navigation {
            let direction: CGFloat = preferences.reverse ? -1 : 1
            let x = (current.x - base.x) * direction, y = (current.y - base.y) * direction
            if abs(x) >= 210, abs(x) > abs(y) * 1.5 {
                mouse.navigate(forward: x < 0)
                mode = .blocked
            } else if abs(y) >= 210, abs(y) > abs(x) * 1.5 {
                mouse.desktopGesture(up: y < 0)
                mode = .blocked
            }
        }
    }

    private func pairTap(now: TimeInterval) {
        if preferences.smartZoom {
            if now - lastPairTap <= 0.35 { mouse.smartZoom(); lastPairTap = -.infinity }
            else { lastPairTap = now }
        } else if preferences.twoFingerClick { mouse.click(right: true) }
    }

    private func filteredDelta(_ point: CGPoint, threshold: CGFloat) -> CGPoint {
        PointerMotion.hysteresis(point: point, anchor: &filtered, margin: threshold)
    }

    private func center(_ points: [TouchPoint]) -> CGPoint {
        guard !points.isEmpty else { return .zero }
        return CGPoint(x: points.reduce(0) { $0 + $1.x } / CGFloat(points.count), y: points.reduce(0) { $0 + $1.y } / CGFloat(points.count))
    }

    private func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(a.x - b.x, a.y - b.y) }
    private func separation(_ points: [TouchPoint]) -> CGFloat { hypot(points[1].x - points[0].x, points[1].y - points[0].y) }
    private func angle(_ points: [TouchPoint]) -> CGFloat { atan2(points[1].y - points[0].y, points[1].x - points[0].x) }
    private func angleDelta(_ a: CGFloat, _ b: CGFloat) -> CGFloat { atan2(sin(a - b), cos(a - b)) }
}
