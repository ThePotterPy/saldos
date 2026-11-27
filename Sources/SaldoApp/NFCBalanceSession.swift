#if os(iOS)
@preconcurrency import CoreNFC
import Foundation
import CryptoKit
import Observation
import SaldoCore

@MainActor
@Observable
final class NFCBalanceSession: NSObject, NFCTagReaderSessionDelegate {
    var didRead: ((String, CardReading) -> Void)?
    private(set) var message: String?
    private(set) var reading = false

    @ObservationIgnored private var session: NFCTagReaderSession?
    @ObservationIgnored private var processing = false

    func start() {
        guard session == nil else { return }
        message = nil
        guard NFCTagReaderSession.readingAvailable,
              let newSession = NFCTagReaderSession(pollingOption: .iso14443, delegate: self, queue: .main) else {
            message = "Este iPhone no tiene disponible la lectura NFC."
            return
        }

        reading = true
        session = newSession
        newSession.alertMessage = "Acercá tu tarjeta a la parte superior del iPhone."
        newSession.begin()
    }

    nonisolated func tagReaderSessionDidBecomeActive(_ session: NFCTagReaderSession) {}

    nonisolated func tagReaderSession(_ session: NFCTagReaderSession, didInvalidateWithError error: Error) {
        Task { @MainActor in
            guard self.session === session else { return }
            self.session = nil
            reading = false
            processing = false

            let code = (error as? NFCReaderError)?.code
            if code == .readerSessionInvalidationErrorUserCanceled { return }
            if code == .readerErrorSecurityViolation {
                message = "La firma de esta app no habilita la lectura NFC."
            } else if message == nil {
                message = error.localizedDescription
            }
        }
    }

    nonisolated func tagReaderSession(_ session: NFCTagReaderSession, didDetect tags: [NFCTag]) {
        Task { @MainActor in
            guard self.session === session, !processing else { return }
            guard tags.count == 1, let tag = tags.first else {
                session.alertMessage = "Acercá una sola tarjeta a la vez."
                session.restartPolling()
                return
            }
            guard case let .miFare(mifare) = tag, mifare.mifareFamily == .desfire else {
                fail("Acercá una tarjeta Jaha o Más compatible.", session: session)
                return
            }

            processing = true
            do {
                try await session.connect(to: tag)
                let reader = BalanceReader { instruction, parameters in
                    let packet = Self.apdu(instruction: instruction, parameters: parameters)
                    guard let command = NFCISO7816APDU(data: packet) else {
                        throw BalanceReadError.invalidResponse
                    }
                    return try await mifare.sendMiFareISO7816Command(command)
                }
                let result = try await reader.readCard()
                guard self.session === session else { return }
                let token = SHA256.hash(data: mifare.identifier).map { String(format: "%02x", $0) }.joined()
                didRead?(token, result)
                session.alertMessage = "Listo. Podés retirar la tarjeta."
                self.session = nil
                reading = false
                processing = false
                session.invalidate()
            } catch {
                guard self.session === session else { return }
                fail(error.localizedDescription, session: session)
            }
        }
    }

    private func fail(_ description: String, session: NFCTagReaderSession) {
        message = description
        session.invalidate(errorMessage: description)
    }

    private nonisolated static func apdu(instruction: UInt8, parameters: Data) -> Data {
        var packet = Data([0x90, instruction, 0, 0])
        if !parameters.isEmpty {
            packet.append(UInt8(parameters.count))
            packet.append(parameters)
        }
        packet.append(0)
        return packet
    }
}
#endif
