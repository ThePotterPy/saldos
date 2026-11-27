import Foundation

public struct Balance: Equatable, Codable, Sendable {
    public let principal: Int
    public let credit: Int?
    public var net: Int? { credit.map { principal + min($0, 0) } }

    public init(principal: Int, credit: Int?) {
        self.principal = principal
        self.credit = credit
    }
}

public enum BalanceReadError: LocalizedError {
    case unsupportedCard, invalidBalance, invalidResponse, unavailableBalance

    public var errorDescription: String? {
        switch self {
        case .unsupportedCard: return "No se encontró una aplicación de transporte compatible."
        case .invalidBalance: return "El saldo leído tiene un formato inesperado."
        case .invalidResponse: return "La tarjeta devolvió una respuesta inesperada."
        case .unavailableBalance: return "La tarjeta no permitió consultar el saldo."
        }
    }
}

public struct BalanceReader {
    public typealias Exchange = (_ instruction: UInt8, _ parameters: Data) async throws -> (Data, UInt8, UInt8)
    private let exchange: Exchange

    public init(exchange: @escaping Exchange) { self.exchange = exchange }

    // Consulta las mismas operaciones de lectura que el lector Android.
    public func read() async throws -> Balance {
        try await selectTransitApplication()
        return try await readBalance()
    }

    public func readCard() async throws -> CardReading {
        try await selectTransitApplication()
        let balance = try await readBalance()
        let rawRecords = try? await query(0xBB, Data([6, 0, 0, 0, 0, 0, 0]))
        let identity = try? await query(0xBD, Data([1, 0, 0, 0, 32, 0, 0]))
        var number: String?
        var brand: TransitBrand?
        if let identity, identity.count == 32 {
            let bytes = Array(identity)
            let candidate = bytes[2..<9].reduce(UInt64(0)) { ($0 << 8) | UInt64($1) }
            let digits = String(candidate)
            if digits.count == 16 { number = digits }
            let marker = bytes[20]
            if marker == 2 || marker == 3,
               let issuer = try? await query(0xBD, Data([7, 4, 0, 0, 1, 0, 0])),
               (issuer.count == 1 && issuer.first == marker || issuer.count == 64 && Array(issuer)[4] == marker) {
                brand = marker == 3 ? .jaha : .mas
            }
        }
        return CardReading(balance: balance, number: number, brand: brand,
                           movements: rawRecords.flatMap(TransitMovement.decode))
    }

    private func readBalance() async throws -> Balance {
        let principal = try await readValue(file: 9)
        guard principal >= 0 else { throw BalanceReadError.invalidBalance }
        let credit = try? await readValue(file: 12)
        return Balance(principal: principal, credit: credit)
    }

    private func selectTransitApplication() async throws {
        let directory = Array(try await query(0x6A))
        guard directory.count.isMultiple(of: 3) else { throw BalanceReadError.invalidResponse }
        for offset in stride(from: 0, to: directory.count, by: 3) {
            let aid = Array(directory[offset..<offset+3])
            if aid == [0x60, 0, 0] || aid == [0, 0, 0x60] {
                _ = try await query(0x5A, Data(aid))
                return
            }
        }
        throw BalanceReadError.unsupportedCard
    }

    private func readValue(file: UInt8) async throws -> Int {
        let bytes = try await query(0x6C, Data([file]))
        guard bytes.count == 4 else { throw BalanceReadError.invalidBalance }
        let bits = bytes.enumerated().reduce(UInt32(0)) { result, item in
            result | (UInt32(item.element) << (8 * item.offset))
        }
        return Int(Int32(bitPattern: bits))
    }

    private func query(_ instruction: UInt8, _ parameters: Data = Data()) async throws -> Data {
        var result = Data()
        var command = instruction
        var payload = parameters
        for _ in 0..<32 {
            let (body, sw1, sw2) = try await exchange(command, payload)
            guard sw1 == 0x91, result.count + body.count <= 4096 else {
                throw BalanceReadError.invalidResponse
            }
            guard sw2 == 0 || sw2 == 0xAF else { throw BalanceReadError.unavailableBalance }
            result.append(body)
            if sw2 == 0 { return result }
            command = 0xAF
            payload = Data()
        }
        throw BalanceReadError.invalidResponse
    }
}
