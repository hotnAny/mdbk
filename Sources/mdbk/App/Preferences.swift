import Foundation

/// Values kept in UserDefaults.
enum Preferences {
    private static let vaultKey = "defaultVaultPath"

    /// True when launched for tests (MDBK_VAULT set). Such instances keep their state
    /// in a separate domain and leave the user's settings and window frame untouched.
    static let isTestInstance = ProcessInfo.processInfo.environment["MDBK_VAULT"] != nil
    private static let store = isTestInstance ? UserDefaults(suiteName: "local.mdbk.test")! : .standard

    static var defaultVault: URL? {
        get { store.string(forKey: vaultKey).map { URL(fileURLWithPath: $0) } }
        set { store.set(newValue?.path, forKey: vaultKey) }
    }

    /// Per-vault state restored on launch: the last open note and expanded folders.
    struct VaultState {
        var lastNote: URL?
        var expanded: [URL] = []
    }

    private static func stateKey(_ vault: URL) -> String { "vaultState:" + vault.standardizedFileURL.path }

    static func state(for vault: URL) -> VaultState {
        let d = store.dictionary(forKey: stateKey(vault)) ?? [:]
        return VaultState(lastNote: (d["lastNote"] as? String).map { URL(fileURLWithPath: $0) },
                          expanded: (d["expanded"] as? [String] ?? []).map { URL(fileURLWithPath: $0) })
    }

    static func setState(_ state: VaultState, for vault: URL) {
        var d: [String: Any] = ["expanded": state.expanded.map(\.path)]
        if let note = state.lastNote { d["lastNote"] = note.path }
        store.set(d, forKey: stateKey(vault))
    }
}
