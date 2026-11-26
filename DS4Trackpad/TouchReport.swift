import Foundation

struct TouchPoint: Equatable {
    let id: UInt8
    let x: CGFloat
    let y: CGFloat
}

struct TouchSample {
    let timestamp: UInt8
    let touches: [TouchPoint]
}

struct TouchReport {
    let pressed: Bool
    let optionsPressed: Bool
    let samples: [TouchSample]

    static func decode(id: UInt32, bytes: [UInt8]) -> Self? {
        let length: Int
        let offset: Int
        let maximumSamples: Int

        switch id {
        case 0x01: (length, offset, maximumSamples) = (64, 0, 3)
        case 0x11: (length, offset, maximumSamples) = (78, 2, 4)
        default: return nil
        }

        let data = bytes.count == length - 1 ? [UInt8(id)] + bytes : bytes
        guard data.count == length, data.first == UInt8(id) else { return nil }
        let count = Int(data[33 + offset])
        guard count <= maximumSamples else { return nil }

        let samples = (0..<count).map { index in
            let start = 34 + offset + index * 9
            return TouchSample(
                timestamp: data[start],
                touches: [decodePoint(data, start + 1), decodePoint(data, start + 5)].compactMap { $0 }
            )
        }
        return Self(pressed: data[7 + offset] & 0x02 != 0, optionsPressed: data[6 + offset] & 0x20 != 0, samples: samples)
    }

    private static func decodePoint(_ data: [UInt8], _ index: Int) -> TouchPoint? {
        let contact = data[index]
        guard contact & 0x80 == 0 else { return nil }
        let x = Int(data[index + 1]) | (Int(data[index + 2] & 0x0F) << 8)
        let y = (Int(data[index + 2]) >> 4) | (Int(data[index + 3]) << 4)
        return TouchPoint(id: contact & 0x7F, x: CGFloat(x), y: CGFloat(y))
    }
}
