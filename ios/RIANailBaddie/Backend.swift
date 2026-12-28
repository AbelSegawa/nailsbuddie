
import Foundation

enum RIAConfig {
    static let url = "https://abxgtgvktzlgfejdadtj.supabase.co"
    static let key = "sb_publishable_Aal7_U4FlMeF0eAfwx3qsw_-bg6nPeU"
}

struct RIASession: Codable {
    let access_token: String
    let refresh_token: String
    let user: RIAUser
}

struct RIAUser: Codable {
    let id: UUID
    let email: String?
}

struct RIAProduct: Codable, Identifiable {
    let id: UUID
    var name: String
    var description: String?
    var price_ugx: Int64
    var category: String
    var image_url: String?
    var active: Bool
}

struct RIAReceiptLine: Codable, Identifiable {
    var id: String { name + String(unit_price_ugx) }
    let product_id: UUID?
    let name: String
    let unit_price_ugx: Int64
    let quantity: Int

    var total: Int64 {
        unit_price_ugx * Int64(quantity)
    }
}

struct RIAReceipt: Codable, Identifiable {
    let id: UUID
    let receipt_number: String
    let customer_name: String
    let notes: String?
    let subtotal_ugx: Int64
    let items: [RIAReceiptLine]
    let created_at: String
}

struct NewRIAReceipt: Encodable {
    let receipt_number: String
    let customer_name: String
    let notes: String
    let subtotal_ugx: Int64
    let items: [RIAReceiptLine]
    let created_by: UUID
}

enum RIAError: LocalizedError {
    case invalidResponse
    case notAdmin
    case emptyResponse

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "Unexpected response from the server."
        case .notAdmin:
            return "This account is not authorised as an administrator."
        case .emptyResponse:
            return "The server did not return the saved receipt."
        }
    }
}

final class RIAAPI {
    static let shared = RIAAPI()
    private let decoder = JSONDecoder()
    private let encoder = JSONEncoder()

    private init() {}

    private func request(
        _ path: String,
        method: String = "GET",
        token: String? = nil,
        body: Data? = nil,
        prefer: String? = nil
    ) async throws -> Data {
        guard let url = URL(string: RIAConfig.url + path) else {
            throw RIAError.invalidResponse
        }

        var req = URLRequest(url: url)
        req.httpMethod = method
        req.timeoutInterval = 30
        req.setValue(RIAConfig.key, forHTTPHeaderField: "apikey")
        req.setValue(
            "Bearer \(token ?? RIAConfig.key)",
            forHTTPHeaderField: "Authorization"
        )
        req.setValue("application/json", forHTTPHeaderField: "Accept")

        if let body {
            req.httpBody = body
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }

        if let prefer {
            req.setValue(prefer, forHTTPHeaderField: "Prefer")
        }

        let (data, response) = try await URLSession.shared.data(for: req)

        guard let http = response as? HTTPURLResponse else {
            throw RIAError.invalidResponse
        }

        guard (200..<300).contains(http.statusCode) else {
            let serverMessage =
                (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]

            let message = serverMessage?["message"] as? String
                ?? serverMessage?["msg"] as? String
                ?? String(data: data, encoding: .utf8)
                ?? "Request failed: \(http.statusCode)"

            throw NSError(
                domain: "RIA Backend",
                code: http.statusCode,
                userInfo: [NSLocalizedDescriptionKey: message]
            )
        }

        return data
    }

    func login(email: String, password: String) async throws -> RIASession {
        let body = try JSONSerialization.data(withJSONObject: [
            "email": email,
            "password": password
        ])

        let data = try await request(
            "/auth/v1/token?grant_type=password",
            method: "POST",
            body: body
        )

        return try decoder.decode(RIASession.self, from: data)
    }

    func verifyAdmin(_ userID: UUID, token: String) async throws -> Bool {
        let id = userID.uuidString.lowercased()

        let data = try await request(
            "/rest/v1/admin_users?select=user_id&user_id=eq.\(id)&limit=1",
            token: token
        )

        let rows = try decoder.decode([[String: String]].self, from: data)
        return !rows.isEmpty
    }

    func products(token: String) async throws -> [RIAProduct] {
        let data = try await request(
            "/rest/v1/products?select=id,name,description,price_ugx,category,image_url,active&order=created_at.desc",
            token: token
        )

        return try decoder.decode([RIAProduct].self, from: data)
    }

    func receipts(token: String) async throws -> [RIAReceipt] {
        let data = try await request(
            "/rest/v1/receipts?select=id,receipt_number,customer_name,notes,subtotal_ugx,items,created_at&order=created_at.desc",
            token: token
        )

        return try decoder.decode([RIAReceipt].self, from: data)
    }

    func saveReceipt(
        _ receipt: NewRIAReceipt,
        token: String
    ) async throws -> RIAReceipt {
        let body = try encoder.encode(receipt)

        let data = try await request(
            "/rest/v1/receipts",
            method: "POST",
            token: token,
            body: body,
            prefer: "return=representation"
        )

        let saved = try decoder.decode([RIAReceipt].self, from: data)

        guard let first = saved.first else {
            throw RIAError.emptyResponse
        }

        return first
    }

    func addProduct(
        name: String,
        description: String,
        price: Int64,
        category: String,
        imageURL: String,
        token: String
    ) async throws {
        let body = try JSONSerialization.data(withJSONObject: [
            "name": name,
            "description": description,
            "price_ugx": price,
            "category": category,
            "image_url": imageURL,
            "active": true
        ])

        _ = try await request(
            "/rest/v1/products",
            method: "POST",
            token: token,
            body: body,
            prefer: "return=minimal"
        )
    }

    func updateProduct(
        id: UUID,
        active: Bool,
        token: String
    ) async throws {
        let body = try JSONSerialization.data(withJSONObject: [
            "active": active
        ])

        _ = try await request(
            "/rest/v1/products?id=eq.\(id.uuidString.lowercased())",
            method: "PATCH",
            token: token,
            body: body,
            prefer: "return=minimal"
        )
    }

    func deleteProduct(id: UUID, token: String) async throws {
        _ = try await request(
            "/rest/v1/products?id=eq.\(id.uuidString.lowercased())",
            method: "DELETE",
            token: token
        )
    }
}
