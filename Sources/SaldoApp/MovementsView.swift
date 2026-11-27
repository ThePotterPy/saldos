#if os(iOS)
import Foundation
import SwiftUI
import SaldoCore

@MainActor
struct MovementSection: View {
    let card: SavedCard
    let history: CardHistory
    @State private var limit = 30

    private var visible: [TransitMovement] {
        var groups = Set<UUID>()
        return card.movements.filter { movement in
            guard let group = card.labels[movement.id]?.group else { return true }
            return groups.insert(group).inserted
        }
    }

    private func grouped(_ movement: TransitMovement) -> [TransitMovement] {
        guard let group = card.labels[movement.id]?.group else { return [movement] }
        return card.movements.filter { card.labels[$0.id]?.group == group }
    }

    var body: some View {
        Section("Movimientos") {
            if card.movements.isEmpty { Text("Sin movimientos guardados").foregroundStyle(.secondary) }
            ForEach(visible.prefix(limit)) { movement in
                NavigationLink {
                    MovementDetail(cardID: card.id, movement: movement, history: history)
                } label: {
                    let parts = grouped(movement)
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text(movementTitle(movement, all: card.movements))
                            Spacer()
                            Text(guaranies(parts.reduce(0) { $0 + $1.amount })).monospacedDigit()
                        }
                        if let date = movement.localDate {
                            Text(date).font(.caption).foregroundStyle(.secondary)
                        }
                        if let label = card.labels[movement.id] {
                            Text(label.choice.title).font(.caption).foregroundStyle(.tint)
                        }
                    }
                }
            }
            if visible.count > limit {
                Button("Ver más movimientos") { limit += 30 }
            }
        }
    }
}

@MainActor
private struct MovementDetail: View {
    let cardID: UUID
    let movement: TransitMovement
    let history: CardHistory
    @State private var showCatalog = false

    var body: some View {
        if let card = history.latest.first(where: { $0.id == cardID }) {
            let label = card.labels[movement.id]
            let savedParts = label?.group.map { group in card.movements.filter { card.labels[$0.id]?.group == group } }
            let parts = savedParts ?? [movement]
            List {
                Section {
                    Text(guaranies(parts.reduce(0) { $0 + $1.amount })).font(.largeTitle)
                    if let date = movement.localDate { Text(date).foregroundStyle(.secondary) }
                    if parts.count > 1 {
                        ForEach(parts) { part in
                            LabeledContent(part.credit ? "Crédito" : "Saldo principal", value: guaranies(part.amount))
                        }
                    }
                }
                if movement.type == 4 {
                    Section("Bus") {
                        if let label {
                            Text(label.choice.title)
                            if !label.coach.isEmpty { LabeledContent("Coche", value: label.coach) }
                        }
                        Button(label == nil ? "Elegir bus" : "Cambiar bus") { showCatalog = true }
                        if label != nil {
                            Button("Quitar confirmación", role: .destructive) {
                                history.label(cardID: card.id, movementIDs: parts.map(\.id), choice: nil, coach: "")
                            }
                        }
                    }
                }
            }
            .navigationTitle(movementTitle(movement, all: card.movements))
            .sheet(isPresented: $showCatalog) {
                BusPicker(card: card, movement: movement, history: history)
            }
        }
    }
}

@MainActor
private struct BusPicker: View {
    let card: SavedCard
    let movement: TransitMovement
    let history: CardHistory
    @Environment(\.dismiss) private var dismiss
    @State private var catalog: [BusChoice] = []
    @State private var query = ""
    @State private var coach = ""
    @State private var group = false
    @State private var catalogError = false

    private var choices: [BusChoice] {
        let terms = query.split(whereSeparator: \.isWhitespace)
        let prior = Set(card.movements.filter { $0.id != movement.id && $0.reference == movement.reference }
            .compactMap { card.labels[$0.id]?.choice.id })
        if terms.isEmpty {
            return catalog.filter { prior.contains($0.id) } + catalog.filter { $0.route.isEmpty && !prior.contains($0.id) }
        }
        return catalog.filter { choice in terms.allSatisfy { choice.title.localizedStandardContains(String($0)) } }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    TextField("Coche o interno (opcional)", text: $coach)
                    if let partner = movement.splitPartner(in: card.movements) {
                        Toggle("Unir con el movimiento de " + guaranies(partner.amount), isOn: $group)
                    }
                }
                if catalogError {
                    Text("El catálogo local no está disponible.")
                }
                ForEach(choices) { choice in
                    Button(choice.title) {
                        let partner = group ? movement.splitPartner(in: card.movements) : nil
                        history.label(cardID: card.id, movementIDs: [movement.id] + (partner.map { [$0.id] } ?? []),
                                      choice: choice, coach: String(coach.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40)))
                        dismiss()
                    }
                }
            }
            .searchable(text: $query, prompt: "Buscar línea o ramal")
            .navigationTitle("Elegir bus")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } } }
            .task {
                do { catalog = try BusChoice.catalog() }
                catch { catalogError = true }
                let previous = card.labels[movement.id]
                coach = previous?.coach ?? ""
                group = previous?.group != nil
            }
        }
    }
}

private func movementTitle(_ movement: TransitMovement, all: [TransitMovement]) -> String {
    if movement.type == 12 { return "Recarga" }
    guard movement.type == 4 else { return "Operación \(movement.type)" }
    if movement.possibleTransfer(in: all) { return "Posible transbordo" }
    return movement.amount == 0 ? "Viaje sin cobro" : "Viaje"
}
#endif
