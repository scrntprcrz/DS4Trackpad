import Foundation

func fixture(id: UInt8, length: Int, offset: Int) -> [UInt8] {
    var report = [UInt8](repeating: 0, count: length)
    report[0] = id
    report[7 + offset] = 2
    report[6 + offset] = 0x20
    report[33 + offset] = 1
    report[34 + offset] = 255
    report[35 + offset] = 7
    report[36 + offset] = 0xAB
    report[37 + offset] = 0xC3
    report[38 + offset] = 0x21
    report[39 + offset] = 0x80
    return report
}

for (id, length, offset) in [(UInt8(1), 64, 0), (UInt8(17), 78, 2)] {
    let data = fixture(id: id, length: length, offset: offset)
    for bytes in [data, Array(data.dropFirst())] {
        let report = TouchReport.decode(id: UInt32(id), bytes: bytes)!
        precondition(report.pressed)
        precondition(report.optionsPressed)
        precondition(report.samples.count == 1)
        precondition(report.samples[0].timestamp == 255)
        precondition(report.samples[0].touches == [TouchPoint(id: 7, x: 939, y: 540)])
    }
    var released = data
    released[6 + offset] = 0x10
    precondition(TouchReport.decode(id: UInt32(id), bytes: released)?.optionsPressed == false)
    var two = data
    two[39 + offset] = 8
    precondition(TouchReport.decode(id: UInt32(id), bytes: two)?.samples[0].touches.count == 2)
    var empty = data
    empty[35 + offset] = 0x87
    precondition(TouchReport.decode(id: UInt32(id), bytes: empty)?.samples[0].touches.isEmpty == true)
    var invalid = data
    invalid[33 + offset] = 255
    precondition(TouchReport.decode(id: UInt32(id), bytes: invalid) == nil)
    precondition(TouchReport.decode(id: UInt32(id), bytes: [id]) == nil)
}
precondition(TouchReport.decode(id: 2, bytes: []) == nil)
print("TouchReport tests passed")
