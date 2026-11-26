import Foundation

struct PointerMotion {
    static func bounded(_ point: CGPoint, in displays: [CGRect]) -> CGPoint {
        let screens = displays.filter { $0.width >= 1 && $0.height >= 1 && !$0.isInfinite }
        guard !screens.isEmpty else { return point }
        if screens.contains(where: { $0.contains(point) }) { return point }
        return screens.map { clamp(point, to: $0) }.min {
            distanceSquared($0, point) < distanceSquared($1, point)
        } ?? point
    }

    static func target(from position: CGPoint, delta: CGPoint, displays: [CGRect]) -> CGPoint {
        let current = bounded(position, in: displays)
        let proposed = CGPoint(x: current.x + delta.x, y: current.y + delta.y)
        if displays.contains(where: { $0.contains(proposed) }) { return proposed }
        guard let screen = displays.first(where: { $0.contains(current) }) else {
            return bounded(proposed, in: displays)
        }
        let projected = clamp(proposed, to: screen)
        let candidates = displays.filter { other in
            let horizontal = (abs(other.minX - screen.maxX) < 0.01 || abs(other.maxX - screen.minX) < 0.01)
                && max(other.minY, screen.minY) < min(other.maxY, screen.maxY)
            let vertical = (abs(other.minY - screen.maxY) < 0.01 || abs(other.maxY - screen.minY) < 0.01)
                && max(other.minX, screen.minX) < min(other.maxX, screen.maxX)
            return (horizontal || vertical) && crosses(from: current, to: proposed, into: other)
        }
        return ([projected] + candidates.map { clamp(proposed, to: $0) }).min {
            distanceSquared($0, proposed) < distanceSquared($1, proposed)
        } ?? projected
    }

    private static func crosses(from start: CGPoint, to end: CGPoint, into rect: CGRect) -> Bool {
        var lower: CGFloat = 0
        var upper: CGFloat = 1
        for (origin, delta, minimum, maximum) in [(start.x, end.x - start.x, rect.minX, rect.maxX), (start.y, end.y - start.y, rect.minY, rect.maxY)] {
            if delta == 0 {
                if origin < minimum || origin >= maximum { return false }
                continue
            }
            let a = (minimum - origin) / delta
            let b = (maximum - origin) / delta
            lower = max(lower, min(a, b))
            upper = min(upper, max(a, b))
            if lower > upper { return false }
        }
        return lower <= upper
    }

    private static func clamp(_ point: CGPoint, to rect: CGRect) -> CGPoint {
        CGPoint(x: min(max(point.x, rect.minX), rect.maxX - 1), y: min(max(point.y, rect.minY), rect.maxY - 1))
    }

    private static func distanceSquared(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
        let dx = a.x - b.x, dy = a.y - b.y
        return dx * dx + dy * dy
    }

    static func gain(delta: CGPoint, interval: TimeInterval) -> CGFloat {
        let speed = hypot(delta.x, delta.y) / CGFloat(max(0.004, min(interval, 0.05)))
        return 0.72 + min(max((speed - 150) / 1800, 0), 0.78)
    }

    static func hysteresis(point: CGPoint, anchor: inout CGPoint, margin: CGFloat) -> CGPoint {
        let dx = point.x - anchor.x, dy = point.y - anchor.y
        let x = abs(dx) > margin ? dx - (dx > 0 ? margin : -margin) : 0
        let y = abs(dy) > margin ? dy - (dy > 0 ? margin : -margin) : 0
        anchor.x += x
        anchor.y += y
        return CGPoint(x: x, y: y)
    }
}
