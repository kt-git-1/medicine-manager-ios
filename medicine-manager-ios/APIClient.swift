import Foundation

final class APIClient {
    // TODO: あなたのデプロイ先に合わせて変更
    private let baseURL = URL(string: "https://medicine-manager-web.vercel.app")!

    private var deviceToken: String { DeviceTokenStore.shared.ensureToken() }

    enum APIError: LocalizedError {
        case badURL
        case http(Int, String)
        case decode(String)
        case unknown(String)

        var errorDescription: String? {
            switch self {
            case .badURL: return "Bad URL"
            case .http(let code, let msg): return "HTTP \(code): \(msg)"
            case .decode(let msg): return "Decode error: \(msg)"
            case .unknown(let msg): return msg
            }
        }
    }

    private func makeRequest(path: String, method: String, body: Data? = nil) throws -> URLRequest {
        guard let url = URL(string: path, relativeTo: baseURL) else { throw APIError.badURL }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Device \(deviceToken)", forHTTPHeaderField: "Authorization")
        req.httpBody = body
        return req
    }

    private func send<T: Decodable>(_ req: URLRequest, as type: T.Type) async throws -> T {
        let (data, res) = try await URLSession.shared.data(for: req)
        guard let http = res as? HTTPURLResponse else {
            throw APIError.unknown("No HTTP response")
        }

        if !(200...299).contains(http.statusCode) {
            // エラー本文が {error:"..."} なら拾う
            if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let msg = obj["error"] as? String {
                throw APIError.http(http.statusCode, msg)
            }
            let raw = String(data: data, encoding: .utf8) ?? ""
            throw APIError.http(http.statusCode, raw.isEmpty ? "Request failed" : raw)
        }

        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            let raw = String(data: data, encoding: .utf8) ?? ""
            throw APIError.decode(raw.isEmpty ? error.localizedDescription : raw)
        }
    }

    struct ClaimResponse: Codable {
        let ok: Bool?
    }

    func claim(code: String) async throws -> ClaimResponse {
        let body = try JSONSerialization.data(withJSONObject: ["code": code], options: [])
        let req = try makeRequest(path: "/api/pairing/claim", method: "POST", body: body)
        return try await send(req, as: ClaimResponse.self)
    }

    func fetchToday() async throws -> PatientTodayResponse {
        let req = try makeRequest(path: "/api/patient/today", method: "GET")
        return try await send(req, as: PatientTodayResponse.self)
    }

    func takeDose(doseEventId: String) async throws -> PatientTodayResponse.DoseEvent {
        let req = try makeRequest(path: "/api/doses/\(doseEventId)/take", method: "POST", body: Data("{}".utf8))
        let res = try await send(req, as: TakeDoseResponse.self)
        return res.doseEvent
    }
}
