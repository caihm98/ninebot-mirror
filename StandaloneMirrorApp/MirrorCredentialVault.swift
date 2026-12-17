// Copyright (c) 2026 Fancy (zyfzsi) <https://github.com/zyfzsi/NinebotDash>
// SPDX-License-Identifier: GPL-3.0-only
// Licensed under the GNU General Public License v3.0 with additional terms under Section 7 (see NOTICE).

#if os(iOS)
import Foundation
import Security

#if canImport(NinebotDashCore)
import NinebotDashCore
#endif

/// Independent Keychain vault for the standalone NinebotMirror app. Uses its own service name so
/// it never reads or writes NinebotDash credentials.
final class MirrorCredentialVault {
    private let service = "com.zyfzsi.ninebotmirror.ble"
    private let manualAccount = "manual_ble_credentials"
    private let profilesAccount = "vehicle_profiles_v1"

    func loadProfiles() -> [MirrorVehicleProfile] {
        guard let data = try? readItem(account: profilesAccount),
              let profiles = try? JSONDecoder().decode([MirrorVehicleProfile].self, from: data) else {
            return []
        }
        return profiles
    }

    func saveProfiles(_ profiles: [MirrorVehicleProfile]) throws {
        let data = try JSONEncoder().encode(profiles)
        try writeItem(data: data, account: profilesAccount)
    }

    func deleteProfiles() throws {
        try deleteItem(account: profilesAccount)
    }

    func loadCredentials() throws -> NinebotBLECredentials? {
        guard let data = try readItem(account: manualAccount) else { return nil }
        return try JSONDecoder().decode(NinebotBLECredentials.self, from: data)
    }

    func saveCredentials(_ credentials: NinebotBLECredentials) throws {
        let data = try JSONEncoder().encode(credentials)
        try writeItem(data: data, account: manualAccount)
    }

    func deleteCredentials() throws {
        try deleteItem(account: manualAccount)
    }

    private func readItem(account: String) throws -> Data? {
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account,
            kSecReturnData: true,
            kSecMatchLimit: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status), userInfo: [
                NSLocalizedDescriptionKey: "Keychain 读取失败 (\(status))"
            ])
        }
        return result as? Data
    }

    private func writeItem(data: Data, account: String) throws {
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account
        ]
        let attributes: [CFString: Any] = [
            kSecValueData: data,
            kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        let updateStatus = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecSuccess { return }
        if updateStatus == errSecItemNotFound {
            var addQuery = query
            addQuery[kSecValueData] = data
            addQuery[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
            guard addStatus == errSecSuccess else {
                throw NSError(domain: NSOSStatusErrorDomain, code: Int(addStatus), userInfo: [
                    NSLocalizedDescriptionKey: "Keychain 写入失败 (\(addStatus))"
                ])
            }
            return
        }
        throw NSError(domain: NSOSStatusErrorDomain, code: Int(updateStatus), userInfo: [
            NSLocalizedDescriptionKey: "Keychain 更新失败 (\(updateStatus))"
        ])
    }

    private func deleteItem(account: String) throws {
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account
        ]
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status), userInfo: [
                NSLocalizedDescriptionKey: "Keychain 删除失败 (\(status))"
            ])
        }
    }
}
#endif
