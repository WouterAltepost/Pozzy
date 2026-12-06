import Foundation
import Observation

nonisolated struct StoredSession: Codable, Sendable, Equatable {
    var accessToken: String
    var refreshToken: String
    var expiresAt: Date
    var email: String
}

/// Supabase Auth over REST: password sign in, token refresh, sign out. The session lives in the
/// Keychain. Flask validates the access token exactly as it does for the web app.
@Observable
final class Auth {
    enum State: Equatable {
        case restoring
        case signedOut
        case signedIn(email: String)
    }

    private(set) var state: State = .restoring

    @ObservationIgnored private var session: StoredSession?
    @ObservationIgnored private var refreshing: Task<StoredSession, Error>?
    @ObservationIgnored private let config: AppConfig
    @ObservationIgnored private let urlSession: URLSession
    private static let keychainAccount = "supabase.session"

    init(config: AppConfig, urlSession: URLSession = .shared) {
        self.config = config
        self.urlSession = urlSession
    }

    var email: String? {
        if case .signedIn(let email) = state { email } else { nil }
    }

    func restore() {
        if let token = config.devToken {
            session = StoredSession(accessToken: token, refreshToken: "", expiresAt: .distantFuture, email: "Local dev")
            state = .signedIn(email: "Local dev")
            return
        }
        if let data = Keychain.read(Self.keychainAccount),
           let stored = try? JSONDecoder().decode(StoredSession.self, from: data) {
            session = stored
            state = .signedIn(email: stored.email)
        } else {
            state = .signedOut
        }
    }

    func signIn(email: String, password: String) async throws {
        let fresh = try await tokenRequest(grant: "password", body: ["email": email, "password": password])
        persist(fresh)
    }

    func signOut() async {
        let token = session?.accessToken
        clear()
        guard let token, config.devToken == nil else { return }
        var request = URLRequest(url: config.supabaseURL.appending(path: "auth/v1/logout"))
        request.httpMethod = "POST"
        request.setValue(config.supabaseAnonKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        _ = try? await urlSession.data(for: request)
    }

    /// Called by the API client when a refreshed token is still refused.
    func sessionRejected() {
        clear()
    }

    /// A usable access token. Refreshes when it expires within a minute, or when forced after
    /// a 401. Concurrent callers share one refresh.
    func accessToken(forceRefresh: Bool = false) async throws -> String {
        guard let current = session else { throw APIError.signedOut }
        if config.devToken != nil { return current.accessToken }
        if !forceRefresh, current.expiresAt.timeIntervalSinceNow > 60 { return current.accessToken }
        if let refreshing { return try await refreshing.value.accessToken }

        let task = Task { try await tokenRequest(grant: "refresh_token", body: ["refresh_token": current.refreshToken]) }
        refreshing = task
        defer { refreshing = nil }
        do {
            let fresh = try await task.value
            persist(fresh)
            return fresh.accessToken
        } catch AuthError.rejected {
            clear()
            throw APIError.signedOut
        }
    }

    // MARK: - Private

    private func persist(_ fresh: StoredSession) {
        session = fresh
        if let data = try? JSONEncoder().encode(fresh) { Keychain.write(data, for: Self.keychainAccount) }
        state = .signedIn(email: fresh.email)
    }

    private func clear() {
        session = nil
        refreshing?.cancel()
        refreshing = nil
        Keychain.delete(Self.keychainAccount)
        state = .signedOut
    }

    private func tokenRequest(grant: String, body: [String: String]) async throws -> StoredSession {
        var components = URLComponents(url: config.supabaseURL.appending(path: "auth/v1/token"), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "grant_type", value: grant)]
        var request = URLRequest(url: components.url!)
        request.httpMethod = "POST"
        request.setValue(config.supabaseAnonKey, forHTTPHeaderField: "apikey")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(body)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await urlSession.data(for: request)
        } catch {
            throw AuthError.network(error.localizedDescription)
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            let message = (try? JSONDecoder().decode(SupabaseError.self, from: data))?.text ?? "HTTP \(status)"
            // 4xx means the credentials or the refresh token were refused; 408 and 429 are worth a retry.
            let refused = (400..<500).contains(status) && status != 408 && status != 429
            throw refused ? AuthError.rejected(message) : AuthError.network(message)
        }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let token = try decoder.decode(TokenResponse.self, from: data)
        return StoredSession(
            accessToken: token.accessToken,
            refreshToken: token.refreshToken,
            expiresAt: Date().addingTimeInterval(TimeInterval(token.expiresIn)),
            email: token.user?.email ?? session?.email ?? ""
        )
    }
}

nonisolated enum AuthError: LocalizedError, Sendable {
    case rejected(String)
    case network(String)

    var errorDescription: String? {
        switch self {
        case .rejected(let message): message
        case .network(let message): "Could not reach Supabase. \(message)"
        }
    }
}

private nonisolated struct TokenResponse: Decodable {
    struct User: Decodable { let email: String? }
    let accessToken: String
    let refreshToken: String
    let expiresIn: Int
    let user: User?
}

/// Supabase has used several error shapes over time; take whichever text is present.
private nonisolated struct SupabaseError: Decodable {
    let msg: String?
    let message: String?
    let errorDescription: String?
    let error: String?

    enum CodingKeys: String, CodingKey {
        case msg, message, error
        case errorDescription = "error_description"
    }

    var text: String? { msg ?? errorDescription ?? message ?? error }
}
