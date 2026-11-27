import Foundation

public enum TransitBrand: String, Codable, Sendable {
    case jaha = "Jaha"
    case mas = "Más"
}

public struct CardReading: Sendable {
    public let balance: Balance
    public let number: String?
    public let brand: TransitBrand?
    public let movements: [TransitMovement]?
}

public struct TransitMovement: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let type: Int
    public let amount: Int
    public let counter: Int
    public let credit: Bool
    public let student: Bool
    public let localDate: String?
    public let reference: String
    let flags: Int
    let secondaryDate: String?

    public static func decode(_ data: Data) -> [Self]? {
        guard data.count.isMultiple(of: 64), data.count <= 640 else { return nil }
        let bytes = Array(data)
        return stride(from: 0, to: bytes.count, by: 64).reversed().compactMap { start in
            let record = Array(bytes[start..<start + 64])
            let prefix = Array(record.prefix(2))
            let credit = prefix == [0x43, 0x52]
            let student = record.starts(with: [0x45, 0x53, 0x0D])
            guard credit || student || prefix == [0x4D, 0x4F] else { return nil }
            let amount = number(record[10..<14])
            guard amount <= Int(Int32.max) else { return nil }
            return Self(id: hex(record), type: Int(record[9]), amount: amount,
                        counter: number(record[14..<17]), credit: credit, student: student,
                        localDate: date(record[5..<9]), reference: hex(record[17..<24]),
                        flags: Int(record[46]), secondaryDate: date(record[47..<51]))
        }
    }

    public func possibleTransfer(in movements: [Self]) -> Bool {
        guard type == 4, amount == 0, flags == 1 || flags == 5, let secondaryDate else { return false }
        let previous = (counter - 1) & 0xFFFFFF
        return movements.contains { other in
            other.counter == previous && other.type == 4 && other.amount > 0 &&
            other.flags == (flags & ~1) && other.secondaryDate == secondaryDate
        }
    }

    public func splitPartner(in movements: [Self]) -> Self? {
        guard type == 4, amount > 0, let localDate, reference.contains(where: { $0 != "0" }) else { return nil }
        let matches = movements.filter { other in
            let distance = (other.counter - counter) & 0xFFFFFF
            return other.type == 4 && other.amount > 0 && other.credit != credit &&
                (distance == 1 || distance == 0xFFFFFF) && other.localDate == localDate && other.reference == reference
        }
        return matches.count == 1 ? matches.first : nil
    }

    private static func number(_ bytes: ArraySlice<UInt8>) -> Int {
        bytes.reduce(0) { ($0 << 8) | Int($1) }
    }

    private static func hex(_ bytes: some Sequence<UInt8>) -> String {
        bytes.map { String(format: "%02X", $0) }.joined()
    }

    private static func date(_ bytes: ArraySlice<UInt8>) -> String? {
        let raw = number(bytes)
        guard raw > 0 else { return nil }
        let year = 1990 + (raw >> 25)
        let month = (raw >> 21) & 15
        let day = (raw >> 16) & 31
        let hour = (raw >> 11) & 31
        let minute = (raw >> 5) & 63
        let second = (raw & 31) * 2
        let leap = year.isMultiple(of: 4) && (!year.isMultiple(of: 100) || year.isMultiple(of: 400))
        let days = [31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
        guard (1...12).contains(month), (1...days[month - 1]).contains(day),
              hour < 24, minute < 60, second < 60 else { return nil }
        return String(format: "%02d/%02d/%04d %02d:%02d:%02d", day, month, year, hour, minute, second)
    }
}
