import Foundation
import Observation

/// The Flask API. Every call carries the Supabase access token, unwraps the
/// `{ "data": ..., "error": null }` envelope, and retries once with a fresh token on a 401.
@Observable
final class API {
    enum Method: String { case get = "GET", post = "POST", put = "PUT", patch = "PATCH", delete = "DELETE" }

    @ObservationIgnored private let base: URL
    @ObservationIgnored private let auth: Auth
    @ObservationIgnored private let urlSession: URLSession
    @ObservationIgnored private let decoder = API.makeDecoder()
    @ObservationIgnored private let encoder = API.makeEncoder()

    init(base: URL, auth: Auth, urlSession: URLSession = .shared) {
        self.base = base
        self.auth = auth
        self.urlSession = urlSession
    }

    func get<T: Decodable>(_ path: String, query: [String: String] = [:]) async throws -> T {
        try await send(.get, path, query: query)
    }

    func send<T: Decodable>(_ method: Method, _ path: String, query: [String: String] = [:], body: (any Encodable)? = nil) async throws -> T {
        let (data, status) = try await perform(method, path, query: query, body: body)
        return try Self.unwrap(data, status: status, decoder: decoder)
    }

    /// For endpoints that answer `"data": null` when there is nothing yet (no briefing today,
    /// no calendar account): nil instead of an error.
    func getOptional<T: Decodable>(_ path: String, query: [String: String] = [:]) async throws -> T? {
        try await sendOptional(.get, path, query: query)
    }

    func sendOptional<T: Decodable>(_ method: Method, _ path: String, query: [String: String] = [:], body: (any Encodable)? = nil) async throws -> T? {
        let (data, status) = try await perform(method, path, query: query, body: body)
        return try Self.unwrapOptional(data, status: status, decoder: decoder)
    }

    /// The raw bytes of a file endpoint (the weekly report PDF). A failure still answers with
    /// the JSON envelope, so its message reaches the screen.
    func file(_ path: String) async throws -> Data {
        let (data, status) = try await perform(.get, path, query: [:], body: nil)
        guard (200..<300).contains(status) else {
            let _: Ignored? = try Self.unwrapOptional(data, status: status, decoder: decoder)
            throw APIError.http(status)
        }
        return data
    }

    private func perform(_ method: Method, _ path: String, query: [String: String], body: (any Encodable)?) async throws -> (Data, Int) {
        let payload = try body.map { try encoder.encode($0) }
        var retried = false
        while true {
            let token = try await auth.accessToken(forceRefresh: retried)
            let request = makeRequest(method, path, query: query, body: payload, token: token)
            let data: Data
            let response: URLResponse
            do {
                (data, response) = try await urlSession.data(for: request)
            } catch let error as URLError where error.code == .cancelled {
                throw CancellationError()
            } catch {
                throw APIError.network(error.localizedDescription)
            }
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            if status == 401 {
                if !retried {
                    retried = true
                    continue
                }
                auth.sessionRejected()
                throw APIError.signedOut
            }
            return (data, status)
        }
    }

    private func makeRequest(_ method: Method, _ path: String, query: [String: String], body: Data?, token: String) -> URLRequest {
        var components = URLComponents(url: base.appending(path: path), resolvingAgainstBaseURL: false)!
        if !query.isEmpty {
            components.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        }
        var request = URLRequest(url: components.url!)
        request.httpMethod = method.rawValue
        // Claude-backed calls (weekly review, briefing, capture) can take well over 30 seconds.
        request.timeoutInterval = 90
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return request
    }

    // MARK: - Envelope

    nonisolated static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let raw = try container.decode(String.self)
            guard let date = APIDate.parse(raw) else {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not a datetime: \(raw)")
            }
            return date
        }
        return decoder
    }

    nonisolated static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(APIDate.format(date))
        }
        return encoder
    }

    nonisolated static func unwrap<T: Decodable>(_ data: Data, status: Int, decoder: JSONDecoder) throws -> T {
        guard let value: T = try unwrapOptional(data, status: status, decoder: decoder) else {
            throw APIError.decoding("Empty data")
        }
        return value
    }

    nonisolated static func unwrapOptional<T: Decodable>(_ data: Data, status: Int, decoder: JSONDecoder) throws -> T? {
        let envelope: Envelope<T>
        do {
            envelope = try decoder.decode(Envelope<T>.self, from: data)
        } catch {
            if !(200..<300).contains(status) { throw APIError.http(status) }
            throw APIError.decoding(String(describing: error))
        }
        if let error = envelope.error {
            throw APIError.server(code: error.code, message: error.message, status: status)
        }
        guard (200..<300).contains(status) else { throw APIError.http(status) }
        return envelope.data
    }
}

/// For calls whose answer you do not need (deletes answer `{ "deleted": id }`):
/// `let _: Ignored = try await api.send(.delete, "/api/notes/\(id)")`.
nonisolated struct Ignored: Decodable, Sendable {
    init(from decoder: any Decoder) throws {}
}

private nonisolated struct Envelope<T: Decodable>: Decodable {
    struct ServerError: Decodable {
        let code: String
        let message: String
    }

    let data: T?
    let error: ServerError?
}
