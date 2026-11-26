import Foundation

func check(_ condition: @autoclosure () -> Bool, _ name: String) {
    precondition(condition(), name)
    print("PASS: \(name)")
}
let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
let screens = [screen]
let edges: [(CGPoint, CGPoint, CGPoint)] = [
    (CGPoint(x: 1439, y: 450), CGPoint(x: 100, y: 0), CGPoint(x: -3, y: 0)),
    (CGPoint(x: 0, y: 450), CGPoint(x: -100, y: 0), CGPoint(x: 3, y: 0)),
    (CGPoint(x: 700, y: 899), CGPoint(x: 0, y: 100), CGPoint(x: 0, y: -3)),
    (CGPoint(x: 700, y: 0), CGPoint(x: 0, y: -100), CGPoint(x: 0, y: 3))
]
for (index, edge) in edges.enumerated() {
    var cursor = edge.0
    for _ in 0..<1000 { cursor = PointerMotion.target(from: cursor, delta: edge.1, displays: screens) }
    check(cursor == edge.0, "edge \(index) never accumulates overshoot")
    cursor = PointerMotion.target(from: cursor, delta: edge.2, displays: screens)
    check(cursor == CGPoint(x: edge.0.x + edge.2.x, y: edge.0.y + edge.2.y), "edge \(index) immediately reverses")
}
check(PointerMotion.target(from: CGPoint(x: 1439, y: 100), delta: CGPoint(x: 30, y: 30), displays: screens) == CGPoint(x: 1439, y: 130), "slide along edge")
check(PointerMotion.target(from: CGPoint(x: 1800, y: -20), delta: CGPoint(x: -4, y: 4), displays: screens) == CGPoint(x: 1435, y: 4), "recover off-screen position")
let left = CGRect(x: -1280, y: -200, width: 1280, height: 1024)
let right = CGRect(x: 1440, y: 100, width: 1920, height: 1080)
check(PointerMotion.target(from: CGPoint(x: 2, y: 200), delta: CGPoint(x: -20, y: 0), displays: [screen, left, right]) == CGPoint(x: -18, y: 200), "cross negative-origin monitor")
check(PointerMotion.target(from: CGPoint(x: 1438, y: 200), delta: CGPoint(x: 20, y: 0), displays: [screen, left, right]) == CGPoint(x: 1458, y: 200), "cross right monitor")
check(PointerMotion.target(from: CGPoint(x: 1438, y: 20), delta: CGPoint(x: 20, y: 0), displays: [screen, right]) == CGPoint(x: 1439, y: 20), "do not jump into monitor above seam")
check(PointerMotion.target(from: CGPoint(x: 1438, y: 200), delta: CGPoint(x: 5000, y: 0), displays: [screen, right]) == CGPoint(x: 3359, y: 200), "large delta crosses seam and clamps to far edge")
var anchor = CGPoint.zero
check(PointerMotion.hysteresis(point: CGPoint(x: 1, y: -1), anchor: &anchor, margin: 2) == .zero, "jitter ignored")
for x in 3...200 { _ = PointerMotion.hysteresis(point: CGPoint(x: x, y: 0), anchor: &anchor, margin: 2) }
let reversal = PointerMotion.hysteresis(point: CGPoint(x: 194, y: 0), anchor: &anchor, margin: 2)
check(reversal.x == -2, "hysteresis reversal has bounded lag")
check(PointerMotion.gain(delta: CGPoint(x: 10, y: 0), interval: 0.005) > PointerMotion.gain(delta: CGPoint(x: 10, y: 0), interval: 0.04), "acceleration depends on velocity")
let usb = LightbarReport.encode(activity: .click, bluetooth: false)
check(usb.count == 32 && usb[0] == 5 && usb[1] == 2 && Array(usb[6...8]) == [255, 210, 0], "USB LED-only report")
let bt = LightbarReport.encode(activity: .scroll, bluetooth: true)
check(bt.count == 78 && bt[0] == 0x11 && bt[1] == 0xC4 && bt[3] == 2 && Array(bt[8...10]) == [0, 190, 255], "Bluetooth LED-only report")
check(LightbarReport.checksum(Array("123456789".utf8)) == 0xCBF43926, "CRC32 known vector")
let crc = UInt32(bt[74]) | UInt32(bt[75]) << 8 | UInt32(bt[76]) << 16 | UInt32(bt[77]) << 24
check(crc == LightbarReport.checksum([0xA2] + Array(bt.prefix(74))), "Bluetooth CRC signed with output seed")
