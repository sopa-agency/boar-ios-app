import Darwin
import Foundation
import Network
import Observation

/// The memory BOAR holds right now (android `AppMemory.residentBytes`): the physical footprint iOS charges to the app,
/// which is what the jetsam limit is measured against (model pages mapped from the file included once touched).
enum AppMemory {
    static func footprintBytes() -> Int64 {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let kr = withUnsafeMutablePointer(to: &info) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return kr == KERN_SUCCESS ? Int64(info.phys_footprint) : 0
    }
}

/// ONLINE / OFFLINE for the header badge (connectivity.pure.ts isOnline: a satisfied path, not just an interface).
@MainActor
@Observable
final class Connectivity {
    private(set) var online = false
    @ObservationIgnored private let monitor = NWPathMonitor()

    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let online = path.status == .satisfied
            Task { @MainActor in self?.online = online }
        }
        monitor.start(queue: DispatchQueue(label: "team.sopa.boar.connectivity"))
    }

    deinit { monitor.cancel() }
}

/// The drawer footer's live numbers (DrawerFooterStats.tsx): the app's RAM and BOAR's disk use against the catalog
/// budgets, refreshed every 5 s while visible.
@MainActor
@Observable
final class LiveStats {
    private(set) var ramBytes: Int64 = 0
    private(set) var diskBytes: Int64 = 0

    func refresh(services: BoarServices) async {
        let disk = (try? await services.background { $0.storageUsedBytes() }) ?? 0
        ramBytes = AppMemory.footprintBytes()
        diskBytes = disk
    }

    /// "1.8/12GB": one decimal, a whole number without it, the unit once.
    static func usage(_ used: Int64, _ total: Int64) -> String {
        func gb(_ b: Int64) -> String {
            if b <= 0 { return "0" }
            let s = String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), Double(b) / 1_073_741_824)
            return s.hasSuffix(".0") ? String(s.dropLast(2)) : s
        }
        return "\(gb(used))/\(gb(total))GB"
    }
}
