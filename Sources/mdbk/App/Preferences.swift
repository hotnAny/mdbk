import Foundation

/// Values kept in UserDefaults.
enum Preferences {
    private static let vaultKey = "defaultVaultPath"

    static var defaultVault: URL? {
        get { UserDefaults.standard.string(forKey: vaultKey).map { URL(fileURLWithPath: $0) } }
        set { UserDefaults.standard.set(newValue?.path, forKey: vaultKey) }
    }
}
