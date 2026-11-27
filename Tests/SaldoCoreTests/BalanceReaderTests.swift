import Foundation
import XCTest
@testable import SaldoCore

final class BalanceReaderTests: XCTestCase {
    func testNetBalanceAndContinuation() async throws {
        var commands: [UInt8] = []
        let reader = BalanceReader { instruction, parameters in
            commands.append(instruction)
            switch instruction {
            case 0x6A: return (Data([0x60]), 0x91, 0xAF)
            case 0xAF: return (Data([0, 0]), 0x91, 0)
            case 0x5A:
                XCTAssertEqual(parameters, Data([0x60, 0, 0]))
                return (Data(), 0x91, 0)
            case 0x6C where parameters == Data([9]): return (Data([0xD0, 0x07, 0, 0]), 0x91, 0)
            default: return (Data([0xD4, 0xFE, 0xFF, 0xFF]), 0x91, 0)
            }
        }

        let balance = try await reader.read()
        XCTAssertEqual(balance.principal, 2000)
        XCTAssertEqual(balance.net, 1700)
        XCTAssertEqual(commands, [0x6A, 0xAF, 0x5A, 0x6C, 0x6C])
    }

    func testMissingCreditPreservesPrincipal() async throws {
        let reader = BalanceReader { instruction, parameters in
            switch (instruction, Array(parameters)) {
            case (0x6A, []): return (Data([0, 0, 0x60]), 0x91, 0)
            case (0x5A, [0, 0, 0x60]): return (Data(), 0x91, 0)
            case (0x6C, [9]): return (Data([42, 0, 0, 0]), 0x91, 0)
            default: return (Data(), 0x91, 0x9D)
            }
        }

        let balance = try await reader.read()
        XCTAssertEqual(balance, Balance(principal: 42, credit: nil))
        XCTAssertNil(balance.net)
    }
}
