#if os(iOS)
import Foundation
import SwiftUI
import UIKit
import SaldoCore

@main
@MainActor
struct SaldoDeViajeApp: App {
    var body: some Scene {
        WindowGroup { ReaderView() }
    }
}

@MainActor
private struct ReaderView: View {
    @State private var nfc = NFCBalanceSession()
    @State private var history = CardHistory()
    @State private var selectedCardID: UUID?
    @State private var showTools = false

    private var card: SavedCard? {
        history.latest.first(where: { $0.id == selectedCardID }) ?? history.latest.first
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if let card {
                        CardSummary(card: card)
                    } else {
                        Label("Tarjetas Jaha y Más", systemImage: "creditcard")
                        Text("Acercá la tarjeta al borde superior del iPhone después de iniciar la lectura.")
                            .foregroundStyle(.secondary)
                    }
                    Button {
                        nfc.didRead = { token, reading in
                            selectedCardID = history.save(token: token, reading: reading).id
                        }
                        nfc.start()
                    } label: {
                        Label(nfc.reading ? "Leyendo tarjeta…" : "Leer tarjeta", systemImage: "wave.3.right")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(nfc.reading)
                    if let message = nfc.message {
                        Label(message, systemImage: "exclamationmark.circle")
                            .foregroundStyle(.secondary)
                    }
                    if let error = history.storageError {
                        Label(error, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.orange)
                    }
                }
                if history.latest.count > 1, let card {
                    Section("Mis tarjetas") {
                        Picker("Tarjeta", selection: Binding(get: { card.id }, set: { selectedCardID = $0 })) {
                            ForEach(history.latest) { saved in
                                Text(saved.number.map { "•••• " + String($0.suffix(4)) } ?? saved.brand?.rawValue ?? "Tarjeta")
                                    .tag(saved.id)
                            }
                        }
                    }
                }
                if let card {
                    MovementSection(card: card, history: history)
                }
            }
            .navigationTitle("Saldo de viaje")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Herramientas", systemImage: "gearshape") { showTools = true }
                }
            }
            .sheet(isPresented: $showTools) {
                ToolsView(history: history)
            }
        }
    }
}

private struct CardSummary: View {
    let card: SavedCard

    var body: some View {
        let balance = card.balance.net ?? card.balance.principal
        VStack(alignment: .leading, spacing: 8) {
            Text(card.balance.net == nil ? "Saldo principal" : "Saldo")
                .foregroundStyle(.secondary)
            Text(guaranies(balance))
                .font(.largeTitle.weight(.semibold))
                .foregroundStyle(balance < 0 ? Color.orange : Color.primary)
                .monospacedDigit()
            if let brand = card.brand {
                Text("Tarjeta \(brand.rawValue) · marca probable").font(.subheadline)
            }
            if let number = card.number {
                HStack {
                    Text(number).textSelection(.enabled).monospacedDigit()
                    Spacer()
                    Button("Copiar", systemImage: "document.on.document") {
                        UIPasteboard.general.string = number
                    }
                    .buttonStyle(.borderless)
                    .labelStyle(.iconOnly)
                    .accessibilityLabel("Copiar número de tarjeta")
                }
            }
            if card.balance.net == nil {
                Text("No se pudo leer el crédito.").foregroundStyle(.secondary)
            }
            if card.imported == true {
                Text("Saldo de un informe importado.").foregroundStyle(.secondary)
            }
            if let net = card.balance.net, net >= 0 {
                DisclosureGroup("Estimar pasajes") {
                    ForEach([2300, 3400], id: \.self) { fare in
                        LabeledContent(guaranies(fare), value: "\(net / fare)")
                    }
                }
                .font(.subheadline)
            }
            if card.incomplete {
                Text("Lectura parcial. Consultá el historial si faltan movimientos.")
                    .foregroundStyle(.orange)
            }
            Text(card.capturedAt.formatted(date: .abbreviated, time: .shortened))
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }
}

func guaranies(_ amount: Int) -> String {
    "G. " + amount.formatted(.number.locale(Locale(identifier: "es_PY")))
}
#endif
