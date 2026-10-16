import BoarAnswer
import SwiftUI

/// DrawerFooterStats.tsx: the app's RAM and BOAR's disk use against its budgets, and the last answer's speed.
struct SidebarFooter: View {
    @Environment(AppModel.self) private var model
    let lastTokPerSec: Double?

    var body: some View {
        VStack(alignment: .leading) {
            if let services = model.services {
                UsageGauge(label: "RAM", symbol: "memorychip", used: model.stats.ramBytes, total: services.catalog.ramBudgetBytes)
                UsageGauge(label: "Disk", symbol: "internaldrive", used: model.stats.diskBytes, total: services.catalog.storageBudgetBytes)
            }
            if let lastTokPerSec {
                Label("\(Receipt.rate(lastTokPerSec)) tok/s last answer", systemImage: "bolt.fill")
                    .monospacedDigit()
            }
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .padding()
        .task(refreshLoop)
    }

    private func refreshLoop() async {
        guard let services = model.services else { return }
        while !Task.isCancelled {
            await model.stats.refresh(services: services)
            try? await Task.sleep(for: .seconds(5))
        }
    }
}
