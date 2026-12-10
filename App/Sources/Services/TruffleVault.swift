import BoarCore
import Foundation
import Observation
import StoreKit
import os
#if os(iOS)
import UIKit
#endif

/// Boar Avatars on this device (android app/appearance `TruffleVault.kt`; the code says vault and truffle): counts what
/// the vault's rules need (BoarCore `Vault`) as the app is used, stores it in the settings under `truffleVault`, and keeps
/// each newly unlocked avatar for a "New avatar unlocked" message. Everything is counted here and never leaves the device;
/// nothing runs in the background, only when the app opens and when something happens in it. The equipped avatar takes
/// the mascot's place while Boarverse is on (`equipped`).
@MainActor
@Observable
final class TruffleVault {
    /// Boarverse's switch (android SharedPreferences "vault" → `experimental.on`), on by default.
    nonisolated static let enabledKey = "vault.experimental.on"
    /// Whether Settings › Display shows Boarverse's switch (android `SWITCH_SHOWN`). Hidden Nov 28 (adam: "can be hidden.
    /// on by default", 88fe258b), with Boarverse on for everyone in builds with Labs.
    nonisolated static let switchShown = false
    private static let log = BoarLog.logger("vault")

    private(set) var state: Vault.State
    /// Avatars unlocked while Boarverse is on, oldest first, each group (what one event unlocked together, in
    /// `Vault.rules` order) until its one message has been shown (`shown`): a first answer with sources gives the mascot
    /// and the Solar Guardian, and one message used to cover the other (android `fresh`, adam Dec 3).
    private(set) var fresh: [[String]] = []
    /// The avatar chosen in Settings (android `icon`, stored as `iconId`); nil for BOAR's own.
    private(set) var icon: String?
    /// Boarverse: off, BOAR's own avatar and no messages. Avatars are still counted, so turning it on later finds them
    /// waiting. Only builds that show Labs have it, like Android's EXPERIMENTAL_FEATURES; there it's on while the switch
    /// is hidden, and the saved choice (on by default) once it's shown again (`isOn`).
    private(set) var enabled: Bool

    @ObservationIgnored private let settings: AppSettings
    /// The chat's ONLINE badge's monitor (AppModel's): offline answers and no-network days.
    @ObservationIgnored var connectivity: Connectivity?
    /// The App Store's word on this build, asked once per process.
    @ObservationIgnored private var askedStore = false

    /// Nonisolated: `BoarServices` opens off the main actor. It sets the observed values' storage directly (the
    /// Observation macro's `_state`, `_enabled`), as the properties themselves belong to the main actor.
    nonisolated init(settings: AppSettings) {
        self.settings = settings
        #if DEBUG
        // -uiVault <json>: the stored state for captures and UI tests (junk seeds an empty vault).
        if let seed = DebugLaunch.vault { settings.truffleVault = Vault.toJson(Vault.fromJson(seed)) }
        #endif
        let state = Vault.fromJson(settings.truffleVault)
        _state = state
        var on = Self.isOn(stored: AppPaths.defaults.object(forKey: Self.enabledKey) as? Bool)
        #if DEBUG
        // -uiBoarverse YES: on for captures and UI tests, without storing it.
        if DebugLaunch.boarverse { on = Self.available }
        #endif
        _enabled = on
        var icon = settings.iconId
        #if DEBUG
        if let debug = DebugLaunch.icon { icon = debug }
        #endif
        // Only an unlocked avatar, as `equip` checks: a damaged state or -uiIcon of a locked one shows BOAR's own.
        _icon = icon.flatMap { state.unlocked[$0] != nil ? $0 : nil }
    }

    /// The avatar in the mascot's place: the equipped one while Boarverse is on, else nil (BOAR's own).
    var equipped: String? { enabled ? icon : nil }

    /// Boarverse at launch (android `_enabled`): builds with Labs only; on while the switch is hidden, else the saved
    /// choice, on when there's none. Never in BOAR Simple, which has no avatars (as before 88fe258b, when it was off).
    nonisolated static func isOn(stored: Bool?) -> Bool {
        available && (!switchShown || (stored ?? true))
    }

    /// Builds that have Boarverse at all: Labs builds of the full app.
    nonisolated static var available: Bool { LabsBuild.experimental && !Edition.isSimple }

    func setEnabled(_ on: Bool) {
        DebugLog.settingChanged("vault.experimental", old: enabled, new: on)
        enabled = Self.available && (on || !Self.switchShown)
        AppPaths.defaults.set(on, forKey: Self.enabledKey)
        if !enabled { fresh = [] }
        applyIcon()
    }

    /// Erase All Data (Android's "clear app data" empties the vault's preferences too): every count, unlocked avatar
    /// and the Boarverse switch. The state in memory goes with them, or the next `record` would write it all back.
    func erase() {
        state = Vault.State()
        fresh = []
        // As a fresh install starts (Android restarts after clearing its data): Boarverse as `isOn` has it with no choice.
        enabled = Self.isOn(stored: nil)
        askedStore = false
        settings.truffleVault = nil
        AppPaths.defaults.removeObject(forKey: Self.enabledKey)
        equip(nil)
    }

    /// Equips an unlocked avatar, or BOAR's own for nil (or an avatar that isn't unlocked). The mascot changes at once.
    func equip(_ id: String?) {
        let target = id.flatMap { unlocked($0) ? $0 : nil }
        settings.iconId = target
        icon = target
        applyIcon()
    }

    // MARK: app icon

    /// The avatars' app icons are in this build (android TRUFFLE_LAUNCHER_ICONS, here BOAR_LAUNCHER_ICONS in
    /// App.xcconfig, off by default): actool lists them under CFBundleAlternateIcons. Never on the Mac.
    /// Only AppIcon-<id> sets count: INCLUDE_ALL also lists the other edition's main icon (AppIcon / AppIconSimple).
    nonisolated static let launcherIcons: Bool = alternateIcons.contains { $0.hasPrefix("AppIcon-") }

    /// The alternate icons the build carries, by name.
    private nonisolated static let alternateIcons: Set<String> = {
        #if os(iOS)
        let icons = Bundle.main.object(forInfoDictionaryKey: "CFBundleIcons") as? [String: Any]
        return Set((icons?["CFBundleAlternateIcons"] as? [String: Any])?.keys.map { $0 } ?? [])
        #else
        []
        #endif
    }()

    /// The app icon an avatar shows as (`AppIcon-<id>`, scripts/build-launcher-icons.py); nil for BOAR's own, and for
    /// an avatar this build has no icon for (a catalog built before a sync added it, or left half done).
    nonisolated static func iconName(_ id: String?) -> String? {
        id.map { "AppIcon-\($0)" }.flatMap { alternateIcons.contains($0) ? $0 : nil }
    }

    /// A switch is under way: another call waits for it and then checks again (two at once, the second could fail).
    @ObservationIgnored private var switchingIcon = false

    /// Puts the equipped avatar on the app icon if it isn't there yet (android `applyIcon`): at Equip, when Boarverse
    /// changes and when BOAR opens (a restore, or a build without the icons after one with them). iOS only changes it
    /// while BOAR is in front and says so in its own alert, so it happens at once, not when BOAR leaves the screen.
    func applyIcon() {
        #if os(iOS)
        #if DEBUG
        // -uiIcon and -uiBoarverse are for this run only: they leave the real icon (and its alert) alone.
        if DebugLaunch.icon != nil || DebugLaunch.boarverse { return }
        #endif
        let app = UIApplication.shared
        let wanted = Self.iconName(equipped)
        guard !switchingIcon, app.supportsAlternateIcons, app.alternateIconName != wanted,
              app.applicationState == .active else { return }
        switchingIcon = true
        Task {
            do { try await app.setAlternateIconName(wanted) } catch {
                // A refused switch mustn't matter: the avatar in the app has already changed.
                Self.log.error("app icon switch failed: \(error.localizedDescription, privacy: .public)")
            }
            switchingIcon = false
            // Equipped again while it switched: catch up (a no-op when the icon is already right).
            if app.alternateIconName != Self.iconName(equipped) { applyIcon() }
        }
        #endif
    }

    func unlocked(_ id: String) -> Bool { state.unlocked[id] != nil }

    /// The message about this group was shown (or Boarverse went off): the next one, if any, comes up.
    func shown(_ group: [String]) {
        fresh.removeAll { $0 == group }
    }

    /// Changes the facts and unlocks what they now earn. Saved only when something changed.
    func record(_ change: (inout Vault.Facts) -> Void) {
        let before = state
        var facts = before.facts
        change(&facts)
        let now = Int64((Date().timeIntervalSince1970 * 1000).rounded(.down))
        let (after, unearthed) = Vault.apply(before, facts: facts, today: .today(), now: now)
        guard after != before else { return }
        state = after
        settings.truffleVault = Vault.toJson(after)
        // Only avatars this build has art for are announced (android `FreshTruffle` skips the rest).
        if enabled {
            let news = Vault.Counting.announced(unearthed).filter(TruffleArt.has)
            if !news.isEmpty { fresh.append(news) }
        }
    }

    /// On launch, when the app comes back, and after leaving a screen that changes what's installed: the day, a day with
    /// no network at all (iOS has no airplane-mode API), the lock, and what the app's files say. Every iPhone and Mac
    /// counts as de-Googled (decided 2026-11-11), so `stealth` unlocks at the first open like `tactical`.
    func onOpen(pinOn: Bool, packs: Int, hfModels: Int) async {
        let noNetwork = await connectivity?.settledStatus() == .unsatisfied
        record {
            $0 = Vault.Counting.opened($0, today: .today(), noNetwork: noNetwork, pinOn: pinOn, packs: packs, hfModels: hfModels,
                                       sourceBuild: Self.debugBuild, degoogled: true)
        }
        checkStoreEnvironment()
        applyIcon()
    }

    /// After an answer that wrote something; `tokPerSec` only when the model generated it (not an instant Labs answer);
    /// `plugin`: the id of the plugin that answered or helped, nil for none.
    func answered(sourced: Bool, deep: Bool, portuguese: Bool, tokPerSec: Double?, newChat: Bool, plugin: String? = nil) {
        // Offline as the chat's ONLINE badge sees it: no satisfied path.
        let offline = connectivity?.online != true
        let night = Vault.isNight(hour: Calendar.current.component(.hour, from: Date()))
        record {
            $0 = Vault.Counting.answered(Vault.pluginAnswered($0, plugin), sourced: sourced, deep: deep, portuguese: portuguese,
                                         tokPerSec: tokPerSec, newChat: newChat, offline: offline, night: night)
        }
    }

    /// A Daily Quiz question answered; `epochDay` is the quiz's day.
    func quizAnswered(right: Bool, epochDay: Int64) {
        record { $0 = Vault.Counting.quizAnswered($0, right: right, day: Vault.Day(epochDay: epochDay)) }
    }

    // MARK: source build

    /// A debug build was built from source by whoever runs it.
    private static var debugBuild: Bool {
        #if DEBUG
        true
        #else
        false
        #endif
    }

    /// Not from the App Store or TestFlight: the App Store says the build came from Xcode. Asked once, in the background;
    /// an error (offline, no receipt) counts nothing.
    private func checkStoreEnvironment() {
        guard !askedStore, !state.facts.sourceBuild else { return }
        askedStore = true
        #if os(macOS)
        // A Mac app with no receipt didn't come from the App Store or TestFlight, and asking may open the App Store's
        // sign-in. (The receipt's path, as `appStoreReceiptURL` is deprecated.)
        let receipt = Bundle.main.bundleURL.appending(path: "Contents/_MASReceipt/receipt")
        guard FileManager.default.fileExists(atPath: receipt.path(percentEncoded: false)) else { return }
        #endif
        Task { [weak self] in
            guard let result = try? await AppTransaction.shared else { return }
            let transaction = switch result {
            case .verified(let t), .unverified(let t, _): t
            }
            guard transaction.environment == .xcode else { return }
            Self.log.info("built from source (Xcode environment)")
            self?.record { $0.sourceBuild = true }
        }
    }
}
