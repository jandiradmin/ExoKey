import AppKit
import Security

/// Accessibility and Input Monitoring: the names of their pages in this macOS, and old records after a change of signature.
enum Permissions {
    /// macOS renames these pages ("Accessibility" is "System & App Protection Override" since 27.3), so the names are read
    /// from System Settings itself, in the language it is shown in.
    static func pageNames(table: URL = URL(fileURLWithPath: "/System/Library/ExtensionKit/Extensions/SecurityPrivacyExtension.appex/Contents/Resources/Localizable.loctable"),
                          languages: [String] = Locale.preferredLanguages) -> (accessibility: String, input: String)? {
        guard let data = try? Data(contentsOf: table),
              let all = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let lang = Bundle.preferredLocalizations(from: all.keys.filter { all[$0] is [String: Any] }, forPreferences: languages).first,
              let t = all[lang] as? [String: Any],
              let a = t["ACCESSIBILITY"] as? String, let i = t["LISTEN_EVENT"] as? String, !a.isEmpty, !i.isEmpty else { return nil }
        return (a, i)
    }

    /// The team that signed this copy; "-" for local builds without one.
    static var signer: String {
        var code: SecStaticCode?, info: CFDictionary?
        guard SecStaticCodeCreateWithPath(Bundle.main.bundleURL as CFURL, [], &code) == errSecSuccess, let code,
              SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess else { return "-" }
        return (info as? [String: Any])?[kSecCodeInfoTeamIdentifier as String] as? String ?? "-"
    }

    /// macOS ties a permission to the signature. After a change of it (0.3 → 1.0) the old record stays in the list, looks
    /// switched on and does not work. Such records of ExoKey are removed, once for every signer; a new install has none.
    static func forgetOldRecords() {
        let key = "permissionsSigner", now = signer
        guard UserDefaults.standard.string(forKey: key) != now, let id = Bundle.main.bundleIdentifier else { return }
        UserDefaults.standard.set(now, forKey: key)
        for service in ["Accessibility", "ListenEvent"] {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
            p.arguments = ["reset", service, id]
            p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
            guard (try? p.run()) != nil else { continue }
            p.waitUntilExit()
            Log.write("permissions: old \(service) record removed, status=\(p.terminationStatus)")
        }
    }

    /// Permissions work with this signature: nothing to clean up later.
    static func remember() { UserDefaults.standard.set(signer, forKey: "permissionsSigner") }
}
