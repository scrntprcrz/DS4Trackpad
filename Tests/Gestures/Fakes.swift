import Foundation

final class Preferences {
    var tapToClick = true
    var scrollEnabled = false
    var reverse = false
    var zoomEnabled = true
    var rotationEnabled = false
    var smartZoom = false
    var twoFingerClick = true
    var axisLock = true
    var swipeEnabled = false
}

final class MouseController {
    static var events: [String] = []
    static var movements: [CGPoint] = []
    static var scrolls: [CGPoint] = []
    static var transforms: [CGPoint] = []
    var onActivity: ((GestureActivity) -> Void)?
    func resetPointerTiming() {}
    private var button: Bool?
    init(preferences: Preferences) {}
    func move(dx: CGFloat, dy: CGFloat) { Self.events.append("move"); Self.movements.append(CGPoint(x: dx, y: dy)) }
    func scroll(dx: CGFloat, dy: CGFloat) { Self.events.append("scroll"); Self.scrolls.append(CGPoint(x: dx, y: dy)) }
    func clearScroll(allowMomentum: Bool = false) {}
    func beginTransform() { Self.events.append("transformStart") }
    func transform(zoom: CGFloat, rotation: CGFloat) { Self.transforms.append(CGPoint(x: zoom, y: rotation)) }
    func endTransform() {}
    func smartZoom() { Self.events.append("smartZoom") }
    func navigate(forward: Bool) { Self.events.append(forward ? "forward" : "back") }
    func desktopGesture(up: Bool) { Self.events.append(up ? "missionControl" : "expose") }
    func press(right: Bool) { guard button == nil else { return }; button = right; Self.events.append(right ? "rightDown" : "leftDown") }
    func release() { guard let button else { return }; Self.events.append(button ? "rightUp" : "leftUp"); self.button = nil }
    func click(right: Bool) { press(right: right); release() }
}
