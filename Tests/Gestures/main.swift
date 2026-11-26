import Foundation

let prefs = Preferences()
let controller = TouchpadController(preferences: prefs)
var clock = 1.0
var stamp: UInt8 = 0
func p(_ x: CGFloat, _ y: CGFloat = 100, _ id: UInt8 = 1) -> TouchPoint { TouchPoint(id: id, x: x, y: y) }
func send(_ points: [TouchPoint], pressed: Bool = false, options: Bool = false, dt: Double = 0.04) {
    clock += dt
    stamp &+= 1
    controller.update(TouchReport(pressed: pressed, optionsPressed: options, samples: [TouchSample(timestamp: stamp, touches: points)]), now: clock)
}
func reset() {
    controller.reset()
    MouseController.events = []; MouseController.movements = []; MouseController.scrolls = []; MouseController.transforms = []
    prefs.reverse = false; prefs.scrollEnabled = false; prefs.zoomEnabled = true; prefs.rotationEnabled = false; prefs.smartZoom = false; prefs.twoFingerClick = true; prefs.swipeEnabled = false; prefs.tapToClick = true
}
func check(_ condition: @autoclosure () -> Bool, _ name: String) { precondition(condition(), name); print("PASS: \(name)") }
reset(); send([p(100)]); send([p(106, 104)]); send([])
check(MouseController.events == ["leftDown", "leftUp"], "tap without cursor drift")
reset(); send([p(100)]); send([p(110)]); send([p(115)], pressed: true); send([p(125)], pressed: true); send([p(135)], pressed: true); send([p(140)]); send([])
check(MouseController.events == ["leftDown", "leftUp"], "physical click with finger wobble")
reset(); send([p(100)]); send([p(150)]); send([p(170)]); send([p(190)], dt: 0.01); send([p(205)], pressed: true); send([])
check(MouseController.movements.isEmpty, "buffered motion discarded on click")
reset(); send([p(100)]); send([p(145)]); send([p(180)]); send([p(210)]); send([p(240)]); send([])
check(MouseController.movements.contains { $0.x > 0 }, "deliberate pointer motion")
reset(); prefs.reverse = true; send([p(100)]); send([p(145)]); send([p(180)]); send([p(210)]); send([])
check(MouseController.movements.contains { $0.x < 0 }, "reverse pointer")
reset(); send([p(100)], pressed: true); send([p(160)], pressed: true, dt: 0.08); send([p(190)], pressed: true); send([])
check(MouseController.events == ["leftDown", "move", "leftUp"], "intentional physical drag")
reset(); prefs.scrollEnabled = true; send([p(100), p(300, 100, 2)]); send([p(104, 150), p(304, 150, 2)]); send([p(110, 210), p(310, 210, 2)]); send([p(110, 215)]); send([p(150, 240)]); send([])
check(!MouseController.scrolls.isEmpty && MouseController.scrolls.allSatisfy { $0.x == 0 && $0.y > 0 } && MouseController.movements.isEmpty, "scroll axis lock and no pointer on finger lift")
reset(); send([p(100), p(300, 100, 2)]); send([p(100, 160), p(300, 160, 2)]); send([p(100, 220), p(300, 220, 2)]); send([p(100)]); send([])
check(MouseController.events.isEmpty, "scroll disabled")
reset(); prefs.scrollEnabled = true; send([p(300), p(500, 100, 2)]); send([p(260), p(540, 100, 2)]); send([p(230), p(570, 100, 2)]); send([p(230, 160), p(570, 160, 2)]); send([])
check(MouseController.transforms.contains { $0.x > 0 } && MouseController.scrolls.isEmpty && MouseController.movements.isEmpty, "pinch zoom separated from scroll")
reset(); prefs.rotationEnabled = true; send([p(300, 300), p(500, 300, 2)]); send([p(320, 240), p(480, 360, 2)]); send([p(360, 210), p(440, 390, 2)]); send([])
check(MouseController.transforms.contains { abs($0.y) > 0 }, "rotation detected")
reset(); send([p(100), p(300, 100, 2)]); send([])
check(MouseController.events == ["rightDown", "rightUp"], "two-finger right click")
reset(); prefs.smartZoom = true; send([p(100), p(300, 100, 2)]); send([]); send([p(100), p(300, 100, 2)]); send([])
check(MouseController.events == ["smartZoom"], "two-finger double tap")
reset(); prefs.swipeEnabled = true; send([p(300), p(500, 100, 2)]); send([p(350), p(550, 100, 2)]); send([p(550), p(750, 100, 2)]); send([])
check(MouseController.events == ["back"], "navigation swipe")
reset(); send([p(100)], options: true); send([p(200)], options: true); send([])
check(MouseController.events == ["rightDown", "rightUp"], "OPTIONS freezes cursor")
reset(); prefs.scrollEnabled = true; send([p(100), p(300, 100, 2)]); send([p(105, 104), p(304, 105, 2)]); send([p(102, 101), p(302, 102, 2)]); send([], dt: 0.3)
check(MouseController.events.isEmpty, "stationary pair does not scroll")
reset(); send([p(100), p(300, 100, 2)]); send([p(100)]); send([p(140)]); send([])
check(MouseController.events.isEmpty, "staggered pair release with motion is not a click")
reset(); send([p(100), p(300, 100, 2)]); send([p(100)]); send([])
check(MouseController.events == ["rightDown", "rightUp"], "staggered pair tap commits only on final lift")
reset(); prefs.scrollEnabled = true; prefs.reverse = true; send([p(100), p(300, 100, 2)]); send([p(100, 150), p(300, 150, 2)]); send([p(100, 200), p(300, 200, 2)]); send([])
check(MouseController.scrolls.contains { $0.y < 0 }, "reverse scroll")
reset(); prefs.scrollEnabled = true; send([p(100), p(300, 100, 2)]); send([p(300, 150, 2), p(100, 150)]); send([p(300, 200, 2), p(100, 200)]); send([])
check(!MouseController.scrolls.isEmpty && MouseController.transforms.isEmpty, "touch IDs remain stable when report order changes")
reset(); send([p(100)]); send([p(140)]); send([p(180)], dt: 0.01); send([p(165)], dt: 0.02); send([p(150)], dt: 0.02); send([p(135)], dt: 0.02); send([])
check(!MouseController.movements.isEmpty && MouseController.movements.allSatisfy { $0.x < 0 }, "reversal discards queued motion in old direction")
reset(); send([p(100)]); send([p(140)]); for x in 141...160 { send([p(CGFloat(x))], dt: 0.01) }; send([])
check(MouseController.movements.contains { $0.x > 0 }, "small sustained movements accumulate through hysteresis")
print("All gesture tests passed")
