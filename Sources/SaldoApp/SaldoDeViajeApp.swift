#if os(iOS)
import Foundation
import SwiftUI
import SaldoCore

@main
@MainActor
struct SaldoDeViajeApp: App {
    var body: some Scene {
        WindowGroup {
            BalanceView()
        }
    }
}

@MainActor
private struct BalanceView: View {
    @State private var nfc = NFCBalanceSession()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    resultCard
                    Button {
                        nfc.start()
                    } label: {
                        Label(nfc.reading ? "Leyendo tarjeta…" : "Leer tarjeta", systemImage: "wave.3.right")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(nfc.reading)

                    if let message = nfc.message {
                        Label(message, systemImage: "exclamationmark.circle")
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(20)
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
            }
            .navigationTitle("Saldo de viaje")
        }
    }

    private var resultCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let balance = nfc.balance {
                Text(balance.net == nil ? "Saldo principal" : "Saldo")
                    .foregroundStyle(.secondary)
                Text("G. " + (balance.net ?? balance.principal).formatted(.number.locale(Locale(identifier: "es_PY"))))
                    .font(.largeTitle.weight(.semibold))
                    .foregroundStyle((balance.net ?? balance.principal) < 0 ? Color.orange : .primary)
                    .monospacedDigit()
                if balance.net == nil {
                    Text("No se pudo leer el crédito.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            } else {
                Label("Tarjetas Jaha y Más", systemImage: "creditcard")
                    .font(.title3.weight(.semibold))
                Text("Tocá Leer tarjeta y acercala a la parte superior del iPhone.")
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 24))
    }
}
#endif
