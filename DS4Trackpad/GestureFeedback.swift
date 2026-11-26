import Foundation

enum GestureActivity: Equatable {
    case idle, pointer, click, rightClick, drag, scroll, zoom, rotation, swipe

    var rgb: (UInt8, UInt8, UInt8) {
        switch self {
        case .idle: return (0, 25, 100)
        case .pointer: return (0, 220, 65)
        case .click: return (255, 210, 0)
        case .rightClick: return (255, 85, 0)
        case .drag: return (255, 0, 35)
        case .scroll: return (0, 190, 255)
        case .zoom: return (135, 35, 255)
        case .rotation: return (255, 20, 160)
        case .swipe: return (200, 200, 200)
        }
    }
}

struct LightbarReport {
    static func encode(activity: GestureActivity, bluetooth: Bool) -> [UInt8] {
        let (red, green, blue) = activity.rgb
        var bytes = [UInt8](repeating: 0, count: bluetooth ? 78 : 32)
        let offset = bluetooth ? 3 : 1
        bytes[0] = bluetooth ? 0x11 : 0x05
        if bluetooth { bytes[1] = 0xC4 }
        bytes[offset] = 0x02
        bytes[offset + 5] = red
        bytes[offset + 6] = green
        bytes[offset + 7] = blue
        if bluetooth {
            let crc = checksum([0xA2] + Array(bytes.prefix(74)))
            for index in 0..<4 { bytes[74 + index] = UInt8(truncatingIfNeeded: crc >> (index * 8)) }
        }
        return bytes
    }

    static func checksum(_ bytes: [UInt8]) -> UInt32 {
        var crc: UInt32 = 0xFFFFFFFF
        for byte in bytes {
            crc ^= UInt32(byte)
            for _ in 0..<8 { crc = (crc >> 1) ^ ((crc & 1) != 0 ? 0xEDB88320 : 0) }
        }
        return ~crc
    }
}
