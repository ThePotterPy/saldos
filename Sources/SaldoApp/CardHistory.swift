#if os(iOS)
import Foundation
import Observation
import SaldoCore

struct BusLabel: Codable, Equatable {
    let choice: BusChoice
    let coach: String
    let group: UUID?
}

struct SavedCard: Codable, Identifiable {
    let id: UUID
    var capturedAt: Date
    var balance: Balance
    var number: String?
    var brand: TransitBrand?
    var movements: [TransitMovement]
    var labels: [String: BusLabel]
    var incomplete: Bool
    var imported: Bool?
}

@Observable
@MainActor
final class CardHistory {
    private(set) var cards: [String: SavedCard] = [:]
    private(set) var storageError: String?
    @ObservationIgnored private let file = URL.applicationSupportDirectory.appending(path: "travel-cards-ios.json")
    @ObservationIgnored private var canWrite = true

    var latest: [SavedCard] { cards.values.sorted { $0.capturedAt > $1.capturedAt } }

    init() {
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        do {
            cards = try JSONDecoder().decode([String: SavedCard].self, from: Data(contentsOf: file))
        } catch {
            canWrite = false
            storageError = "No se pudo abrir el historial guardado."
        }
    }

    func save(token: String, reading: CardReading, imported: Bool = false) -> SavedCard {
        let matches = reading.number.map { number in cards.filter { $0.value.number == number } } ?? [:]
        let previousToken = matches.count == 1 ? matches.keys.first : nil
        let key = (imported ? previousToken : nil) ?? token
        let priorImport = previousToken.flatMap { $0.hasPrefix("import:") ? cards[$0] : nil }
        var card = cards[key] ?? priorImport ?? SavedCard(id: UUID(), capturedAt: .now, balance: reading.balance,
                                            number: nil, brand: nil, movements: [], labels: [:], incomplete: true)
        if !imported || card.imported != false {
            card.capturedAt = .now
            card.balance = reading.balance
            card.incomplete = reading.balance.credit == nil || reading.movements == nil || reading.number == nil
            card.imported = imported
        }
        card.number = reading.number ?? card.number
        card.brand = reading.brand ?? card.brand
        if let movements = reading.movements {
            var seen = Set<String>()
            card.movements = Array((imported && card.imported == false ? card.movements + movements : movements + card.movements).filter { seen.insert($0.id).inserted }.prefix(1000))
            let retained = Set(card.movements.map(\.id))
            card.labels = card.labels.filter { retained.contains($0.key) }
        }
        cards[key] = card
        if let previousToken, previousToken != key, priorImport != nil { cards.removeValue(forKey: previousToken) }
        let retainedCards = Set(latest.prefix(16).map(\.id))
        cards = cards.filter { retainedCards.contains($0.value.id) }
        persist()
        return card
    }

    func label(cardID: UUID, movementIDs: [String], choice: BusChoice?, coach: String) {
        guard let token = cards.first(where: { $0.value.id == cardID })?.key,
              var card = cards[token] else { return }
        let previousGroups = Set(movementIDs.compactMap { card.labels[$0]?.group })
        if !previousGroups.isEmpty {
            for (id, existing) in card.labels where existing.group.map(previousGroups.contains) == true {
                card.labels[id] = BusLabel(choice: existing.choice, coach: existing.coach, group: nil)
            }
        }
        let group: UUID? = movementIDs.count > 1 ? UUID() : nil
        for id in movementIDs {
            card.labels[id] = choice.map { BusLabel(choice: $0, coach: coach, group: group) }
        }
        cards[token] = card
        persist()
    }

    func clear() {
        do {
            if FileManager.default.fileExists(atPath: file.path) { try FileManager.default.removeItem(at: file) }
            cards = [:]
            canWrite = true
            storageError = nil
        } catch {
            storageError = "No se pudo borrar el historial."
        }
    }

    private func persist() {
        guard canWrite else { return }
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(cards).write(to: file, options: [.atomic, .completeFileProtection])
            storageError = nil
        } catch {
            storageError = "Los cambios por ahora solo están en memoria."
        }
    }
}
#endif
