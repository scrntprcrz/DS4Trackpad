import Foundation
import Combine

final class Preferences: ObservableObject {
    private let defaults = UserDefaults.standard

    @Published var lightbarFeedback: Bool { didSet { defaults.set(lightbarFeedback, forKey: "lightbarFeedback") } }
    @Published var menuFeedback: Bool { didSet { defaults.set(menuFeedback, forKey: "menuFeedback") } }
    @Published var sensitivity: Double { didSet { defaults.set(sensitivity, forKey: "sensitivity") } }
    @Published var reverse: Bool { didSet { defaults.set(reverse, forKey: "reverse") } }
    @Published var scrollSensitivity: Double { didSet { defaults.set(scrollSensitivity, forKey: "scrollSensitivity") } }
    @Published var scrollEnabled: Bool { didSet { defaults.set(scrollEnabled, forKey: "scrollEnabled") } }
    @Published var naturalScroll: Bool { didSet { defaults.set(naturalScroll, forKey: "naturalScroll") } }
    @Published var tapToClick: Bool { didSet { defaults.set(tapToClick, forKey: "tapToClick") } }
    @Published var startAutomatically: Bool { didSet { defaults.set(startAutomatically, forKey: "startAutomatically") } }

    @Published var zoomEnabled: Bool { didSet { defaults.set(zoomEnabled, forKey: "zoomEnabled") } }
    @Published var rotationEnabled: Bool { didSet { defaults.set(rotationEnabled, forKey: "rotationEnabled") } }
    @Published var smartZoom: Bool { didSet { defaults.set(smartZoom, forKey: "smartZoom") } }
    @Published var twoFingerClick: Bool { didSet { defaults.set(twoFingerClick, forKey: "twoFingerClick") } }
    @Published var axisLock: Bool { didSet { defaults.set(axisLock, forKey: "axisLock") } }
    @Published var swipeEnabled: Bool { didSet { defaults.set(swipeEnabled, forKey: "swipeEnabled") } }
    @Published var nativeGestures: Bool { didSet { defaults.set(nativeGestures, forKey: "nativeGestures") } }
    @Published var pointerAcceleration: Bool { didSet { defaults.set(pointerAcceleration, forKey: "pointerAcceleration") } }

    @Published var momentumScroll: Bool { didSet { defaults.set(momentumScroll, forKey: "momentumScroll") } }

    init() {
        let defaults = UserDefaults.standard
        defaults.register(defaults: ["lightbarFeedback": true, "menuFeedback": true, "zoomEnabled": true, "rotationEnabled": false, "smartZoom": false, "twoFingerClick": true, "axisLock": true, "swipeEnabled": false, "nativeGestures": false, "pointerAcceleration": true, "momentumScroll": false, "sensitivity": 1.8, "reverse": false, "scrollSensitivity": 0.7, "naturalScroll": true, "tapToClick": true, "scrollEnabled": false, "startAutomatically": true])
        if !defaults.bool(forKey: "gestureDefaultsV2") {
            defaults.set(true, forKey: "tapToClick")
            defaults.set(false, forKey: "scrollEnabled")
            defaults.set(true, forKey: "gestureDefaultsV2")
        }
        lightbarFeedback = defaults.bool(forKey: "lightbarFeedback")
        menuFeedback = defaults.bool(forKey: "menuFeedback")
        momentumScroll = defaults.bool(forKey: "momentumScroll")
        zoomEnabled = defaults.bool(forKey: "zoomEnabled")
        rotationEnabled = defaults.bool(forKey: "rotationEnabled")
        smartZoom = defaults.bool(forKey: "smartZoom")
        twoFingerClick = defaults.bool(forKey: "twoFingerClick")
        axisLock = defaults.bool(forKey: "axisLock")
        swipeEnabled = defaults.bool(forKey: "swipeEnabled")
        nativeGestures = defaults.bool(forKey: "nativeGestures")
        pointerAcceleration = defaults.bool(forKey: "pointerAcceleration")
        scrollEnabled = defaults.bool(forKey: "scrollEnabled")
        reverse = defaults.bool(forKey: "reverse")
        sensitivity = defaults.double(forKey: "sensitivity")
        scrollSensitivity = defaults.double(forKey: "scrollSensitivity")
        naturalScroll = defaults.bool(forKey: "naturalScroll")
        tapToClick = defaults.bool(forKey: "tapToClick")
        startAutomatically = defaults.bool(forKey: "startAutomatically")
    }
}
