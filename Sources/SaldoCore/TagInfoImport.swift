import Foundation

public enum TagInfoImport {
    public static func read(_ text: String) throws -> CardReading {
        guard (text.contains("MIFARE DESFire EV1") || text.contains("MIFARE DESFire EV3")),
              text.contains("Application ID 0x600000") else { throw BalanceReadError.unsupportedCard }
        guard let principal = value(section(text, id: "09")), principal >= 0 else {
            throw BalanceReadError.unavailableBalance
        }
        let identity = section(text, id: "01")
        let issuer = section(text, id: "07")
        let number = identity.count == 32 ? String(identity[2..<9].reduce(UInt64(0)) { ($0 << 8) | UInt64($1) }) : nil
        var brand: TransitBrand?
        if identity.count == 32, let marker = issuer.count == 64 ? issuer[4] : issuer.count == 1 ? issuer.first : nil,
           marker == identity[20] {
            brand = marker == 2 ? .mas : marker == 3 ? .jaha : nil
        }
        let records = section(text, id: "06")
        return CardReading(balance: Balance(principal: principal, credit: value(section(text, id: "0C"))),
                           number: number.flatMap { $0.count == 16 ? $0 : nil },
                           brand: brand, movements: records.isEmpty ? nil : TransitMovement.decode(Data(records)))
    }

    private static func section(_ text: String, id: String) -> [UInt8] {
        let pattern = "(?s)  - File ID 0x" + id + ":(.*?)(?=  - File ID|\\z)"
        guard let range = text.range(of: pattern, options: .regularExpression),
              let contents = text[range].range(of: "~ Contents:") else { return [] }
        let body = String(text[contents.upperBound..<range.upperBound])
        let rowPattern = #"(?m)^\[[0-9A-Fa-f]+\] ((?:[0-9A-Fa-f]{2} ){0,15}[0-9A-Fa-f]{2})(?= +\|)"#
        guard let rows = try? NSRegularExpression(pattern: rowPattern) else { return [] }
        return rows.matches(in: body, range: NSRange(body.startIndex..., in: body)).flatMap { match -> [UInt8] in
            guard let row = Range(match.range(at: 1), in: body) else { return [] }
            return body[row].split(separator: " ").compactMap { UInt8($0, radix: 16) }
        }
    }

    private static func value(_ bytes: [UInt8]) -> Int? {
        guard bytes.count == 4 else { return nil }
        let value = bytes.reversed().reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
        return Int(Int32(bitPattern: value))
    }
}
