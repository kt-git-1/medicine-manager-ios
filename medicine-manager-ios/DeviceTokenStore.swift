import Foundation

final class DeviceTokenStore {
    static let shared = DeviceTokenStore()

    private let key = "patientDeviceToken"
    private(set) var token: String = ""

    private init() {
        _ = ensureToken()
    }

    @discardableResult
    func ensureToken() -> String {
        if let t = UserDefaults.standard.string(forKey: key), !t.isEmpty {
            token = t
            return t
        }
        let t = UUID().uuidString
        UserDefaults.standard.set(t, forKey: key)
        token = t
        return t
    }
}
