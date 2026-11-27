#if os(iOS)
import Foundation
import SwiftUI
import SaldoCore

@MainActor
struct ToolsView: View {
    let history: CardHistory
    @Environment(\.dismiss) private var dismiss
    @State private var showClear = false
    @State private var shareURL: URL?
    @State private var exportError: String?

    var body: some View {
        NavigationStack {
            List {
                Section("Informe") {
                    Button("Generar informe JSON", systemImage: "doc.text") { generateReport() }
                        .disabled(history.latest.isEmpty)
                    if let shareURL {
                        ShareLink(item: shareURL) {
                            Label("Compartir o guardar informe", systemImage: "square.and.arrow.up")
                        }
                    }
                    if let exportError { Text(exportError).foregroundStyle(.orange) }
                }
                Section("Mis tarjetas") {
                    Button("Borrar historial", role: .destructive) { showClear = true }
                        .disabled(history.latest.isEmpty && history.storageError == nil)
                }
                Section("Acerca de") {
                    Text("Saldo de viaje es un proyecto independiente sin financiamiento.")
                    Text("Lee el saldo guardado en tarjetas Jaha y Más compatibles.")
                    LabeledContent("Alias para apoyar el proyecto", value: "5254876").textSelection(.enabled)
                }
            }
            .navigationTitle("Herramientas")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { dismiss() } } }
            .confirmationDialog("¿Borrar las tarjetas, los viajes y las etiquetas guardadas?", isPresented: $showClear) {
                Button("Borrar historial", role: .destructive) {
                    history.clear()
                    shareURL = nil
                }
            }
        }
    }

    private func generateReport() {
        do {
            shareURL = try DeviceReport.write(history.latest)
            exportError = nil
        } catch {
            shareURL = nil
            exportError = "No se pudo generar el informe."
        }
    }
}

private struct DeviceReport: Encodable {
    let format = "saldo-de-viaje-ios"
    let schema = 1
    let generationID: UUID
    let exportedAt: Date
    let cards: [Card]

    struct Card: Encodable {
        let alias: UUID
        let last4: String?
        let brand: TransitBrand?
        let capturedAt: Date
        let balance: Balance
        let incomplete: Bool
        let movements: [Movement]

        init(_ card: SavedCard) {
            alias = card.id
            last4 = card.number.map { String($0.suffix(4)) }
            brand = card.brand
            capturedAt = card.capturedAt
            balance = card.balance
            incomplete = card.incomplete
            movements = card.movements.map { movement in
                Movement(counter: movement.counter, type: movement.type, amount: movement.amount,
                         localDate: movement.localDate, credit: movement.credit, student: movement.student,
                         reference: movement.reference, possibleTransfer: movement.possibleTransfer(in: card.movements),
                         label: card.labels[movement.id])
            }
        }
    }

    struct Movement: Encodable {
        let counter: Int
        let type: Int
        let amount: Int
        let localDate: String?
        let credit: Bool
        let student: Bool
        let reference: String
        let possibleTransfer: Bool
        let label: BusLabel?
    }

    static func write(_ cards: [SavedCard]) throws -> URL {
        let report = DeviceReport(generationID: UUID(), exportedAt: .now, cards: cards.map(Card.init))
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        let timestamp = formatter.string(from: report.exportedAt)
        let name = "Saldo-de-viaje-informe-\(timestamp)_\(report.generationID.uuidString.lowercased()).json"
        let file = URL.temporaryDirectory.appending(path: name)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(report).write(to: file, options: [.atomic, .completeFileProtection])
        return file
    }
}
#endif
