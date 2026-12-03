/// Whether the app's model host loads the model again instead of reusing the one in memory (android `ResidentReload`). An
/// engine setting changed while an answer was being written leaves the model in place (it must finish); the change is kept
/// and the model reloads at the next load that finds it idle, so later answers don't keep the old setup. Pure.
public enum ResidentReload {
    public static func needed(sameFile: Bool, loaded: Bool, repack: Bool, sameEngine: Bool, settingsChanged: Bool, answering: Bool) -> Bool {
        !sameFile || !loaded || repack || !sameEngine || (settingsChanged && !answering)
    }
}
