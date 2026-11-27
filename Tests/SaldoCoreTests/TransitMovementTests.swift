import Foundation
import XCTest
@testable import SaldoCore

final class TransitMovementTests: XCTestCase {
    func testTransfersAndSplitPayments() throws {
        let date = (36 << 25) | (11 << 21) | (26 << 16) | (16 << 11)
        func raw(credit: Bool, amount: UInt8, counter: UInt8, flags: UInt8) -> Data {
            var bytes = Array(repeating: UInt8(0), count: 64)
            bytes[0] = credit ? 0x43 : 0x4D
            bytes[1] = credit ? 0x52 : 0x4F
            bytes[9] = 4
            bytes[13] = amount
            bytes[16] = counter
            bytes[17] = 1
            bytes[46] = flags
            for offset in 0..<4 {
                let part = UInt8(truncatingIfNeeded: date >> ((3 - offset) * 8))
                bytes[5 + offset] = part
                bytes[47 + offset] = part
            }
            return Data(bytes)
        }
        let movements = try XCTUnwrap(TransitMovement.decode(raw(credit: false, amount: 150, counter: 1, flags: 4) +
            raw(credit: true, amount: 50, counter: 2, flags: 4) +
            raw(credit: false, amount: 0, counter: 3, flags: 5)))
        XCTAssertEqual(movements.map(\.counter), [3, 2, 1])
        XCTAssertTrue(movements[0].possibleTransfer(in: movements))
        XCTAssertEqual(movements[1].splitPartner(in: movements)?.counter, 1)
        XCTAssertNil(TransitMovement.decode(Data([1, 2])))
    }

    func testTagInfoImportReadsSignedCredit() throws {
        let text = """
        MIFARE DESFire EV1
        Application ID 0x600000
          - File ID 0x09:
            ~ Contents:
        [0000] D0 07 00 00  | value
          - File ID 0x0C:
            ~ Contents:
        [0000] D4 FE FF FF  | credit
        """
        let reading = try TagInfoImport.read(text)
        XCTAssertEqual(reading.balance.net, 1700)
        XCTAssertNil(reading.movements)
    }

    func testBundledCatalog() throws {
        let catalog = try BusChoice.catalog()
        XCTAssertTrue(catalog.contains { $0.provider == "jaha" })
        XCTAssertTrue(catalog.contains { $0.provider == "mas" })
    }
}
