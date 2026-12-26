import Foundation
import Security

/// Stores API keys in the login Keychain.
///
/// The downloadable app has no Apple developer signature, so to macOS every version is a different app:
/// a new one may not read or replace what an older one saved without asking for your password, once per
/// key. So each version keeps items of its own, under a name of their own (`service`), and an app that is
/// about to be replaced by an update passes its keys on (`handOver`, picked up by `ready` in the new version).
enum Keychain {
    /// The name used up to version 1.5.2.
    private static let firstService = "com.lakshyasingh.BingeLibrary"
    private static let accounts = ["tmdb", "gemini", "omdb", "mcp"]

    private static var service: String {
        get { UserDefaults.standard.string(forKey: "keychainService") ?? firstService }
        set { UserDefaults.standard.set(newValue, forKey: "keychainService") }
    }

    /// Whose items they are: this app's signature, as macOS tells apps apart.
    private static let signature: String = {
        var code: SecCode?, file: SecStaticCode?, info: CFDictionary?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code,
              SecCodeCopyStaticCode(code, [], &file) == errSecSuccess, let file,
              SecCodeCopySigningInformation(file, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
              let info = info as? [String: Any] else { return "" }
        if let team = info[kSecCodeInfoTeamIdentifier as String] as? String { return team }
        return (info[kSecCodeInfoUnique as String] as? Data)?.map { String(format: "%02x", $0) }.joined() ?? ""
    }()

    private static var itemsAreOurs: Bool {
        !signature.isEmpty && UserDefaults.standard.string(forKey: "keychainOwner") == signature
    }

    static func get(_ account: String) -> String? {
        _ = ready
        return read(account, in: service).value
    }

    static func set(_ value: String, for account: String) {
        _ = ready
        save(value, for: account, in: service)
    }

    private static func item(_ account: String, _ service: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }

    private static func read(_ account: String, in service: String) -> (value: String?, status: OSStatus) {
        var query = item(account, service)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &out)
        return ((out as? Data).flatMap { String(data: $0, encoding: .utf8) }, status)
    }

    /// An empty value removes the key.
    @discardableResult
    private static func save(_ value: String, for account: String, in service: String) -> Bool {
        var add = item(account, service)
        SecItemDelete(add as CFDictionary)
        guard !value.isEmpty else { return true }
        add[kSecValueData as String] = Data(value.utf8)
        add[kSecAttrLabel as String] = "Binge Library (\(account))"
        return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
    }

    // MARK: Passing the keys to a new version

    private static var handoverFile: URL {
        URL.applicationSupportDirectory.appending(path: "Binge Library/keys-for-update.json")
    }

    /// Called as the app quits to be replaced by an update: moves the keys to a file only you can read.
    /// They leave the Keychain only once the file is written.
    static func handOver(_ keys: [String: String]) {
        let keys = keys.filter { !$0.value.isEmpty }
        // Not ours yet if you declined a password request.
        guard itemsAreOurs, !keys.isEmpty, let data = try? JSONEncoder().encode(keys) else { return }
        var file = handoverFile
        try? FileManager.default.removeItem(at: file)
        guard FileManager.default.createFile(atPath: file.path, contents: data, attributes: [.posixPermissions: 0o600]),
              (try? Data(contentsOf: file)) == data else { return }
        var noBackup = URLResourceValues()
        noBackup.isExcludedFromBackup = true
        try? file.setResourceValues(noBackup)
        for account in keys.keys { save("", for: account, in: service) }
    }

    /// Runs once, before the first key is read or saved.
    private static let ready: Void = {
        if let data = try? Data(contentsOf: handoverFile),
           let keys = try? JSONDecoder().decode([String: String].self, from: data) {
            // If the Keychain can't be written to, the file stays for the next launch.
            if moveIn(keys) { try? FileManager.default.removeItem(at: handoverFile) }
        } else if !itemsAreOurs {
            // Coming from 1.5.2 or earlier, or a version installed by hand: copy its keys, unless one
            // couldn't be read (then try again next launch). The old items are left alone, so going back
            // to the old version still works.
            let old = accounts.map { ($0, read($0, in: service)) }
            guard old.allSatisfy({ $0.1.status == errSecSuccess || $0.1.status == errSecItemNotFound }) else { return }
            _ = moveIn(Dictionary(uniqueKeysWithValues: old.compactMap { a, r in r.value.map { (a, $0) } }))
        }
    }()

    /// Saves the keys as this version's own, under a new name.
    private static func moveIn(_ keys: [String: String]) -> Bool {
        let fresh = firstService + "." + UUID().uuidString
        guard keys.allSatisfy({ save($0.value, for: $0.key, in: fresh) }) else {
            for account in keys.keys { save("", for: account, in: fresh) }
            return false
        }
        service = fresh
        UserDefaults.standard.set(signature, forKey: "keychainOwner")
        return true
    }
}
