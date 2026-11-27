#if os(iOS)
import Foundation
import CryptoKit
import UniformTypeIdentifiers
import SwiftUI
import SaldoCore

@MainActor
struct ToolsView: View {
    let history: CardHistory
    @Environment(\.dismiss) private var dismiss
    @State private var showClear = false
    @State private var showImport = false
    @State private var importResult: String?
    @State private var includeFullNumbers = false
    @State private var shareURL: URL?
    @State private var exportError: String?

    var body: some View {
        NavigationStack {
            List {
                Section("Informe") {
                    Toggle("Incluir números completos", isOn: $includeFullNumbers)
                        .onChange(of: includeFullNumbers) { _, _ in shareURL = nil }
                    Text("Incluye horarios de viaje y buses de todas las tarjetas guardadas.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Button("Generar informe JSON", systemImage: "doc.text") { generateReport() }
                        .disabled(history.latest.isEmpty)
                    if let shareURL {
                        ShareLink(item: shareURL) {
                            Label("Compartir o guardar informe", systemImage: "square.and.arrow.up")
                        }
                    }
                    if let contact = URL(string: "https://wa.me/595976296932") {
                        Link("Abrir WhatsApp corporativo", destination: contact)
                    }
                    if let exportError { Text(exportError).foregroundStyle(.orange) }
                }
                Section("Mis tarjetas") {
                    Button("Importar TXT de TagInfo", systemImage: "square.and.arrow.down") { showImport = true }
                    if let importResult { Text(importResult).foregroundStyle(.secondary) }
                    Button("Borrar historial", role: .destructive) { showClear = true }
                        .disabled(history.latest.isEmpty && history.storageError == nil)
                }
                Section("Acerca de") {
                    Text("Saldo de viaje es un proyecto independiente sin financiamiento.")
                    Text("Lee el saldo guardado en tarjetas Jaha y Más compatibles.")
                    LabeledContent("Alias para apoyar el proyecto", value: "5254876").textSelection(.enabled)
                }
            }
            .fileImporter(isPresented: $showImport, allowedContentTypes: [.plainText]) { outcome in
                importTagInfo(outcome)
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

    private func importTagInfo(_ outcome: Result<URL, Error>) {
        do {
            let url = try outcome.get()
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            let bytes = try handle.read(upToCount: 1_048_577) ?? Data()
            guard bytes.count <= 1_048_576, let text = String(data: bytes, encoding: .utf8) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            let reading = try TagInfoImport.read(text)
            let keyData = reading.number.map { Data($0.utf8) } ?? bytes
            let key = SHA256.hash(data: keyData).map { String(format: "%02x", $0) }.joined()
            _ = history.save(token: "import:" + key, reading: reading, imported: true)
            shareURL = nil
            importResult = "Informe importado. Podés verlo en Mis tarjetas."
        } catch {
            importResult = "No se pudo importar un TXT compatible."
        }
    }

    private func generateReport() {
        do {
            shareURL = try DeviceReport.write(history.latest, includeFullNumbers: includeFullNumbers)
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
        let cardNumber: String?
        let brand: TransitBrand?
        let capturedAt: Date
        let balance: Balance
        let incomplete: Bool
        let imported: Bool?
        let movements: [Movement]

        init(_ card: SavedCard, includeFullNumbers: Bool) {
            alias = card.id
            last4 = card.number.map { String($0.suffix(4)) }
            cardNumber = includeFullNumbers ? card.number : nil
            brand = card.brand
            capturedAt = card.capturedAt
            balance = card.balance
            incomplete = card.incomplete
            imported = card.imported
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

    static func write(_ cards: [SavedCard], includeFullNumbers: Bool) throws -> URL {
        let report = DeviceReport(generationID: UUID(), exportedAt: .now, cards: cards.map { Card($0, includeFullNumbers: includeFullNumbers) })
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
