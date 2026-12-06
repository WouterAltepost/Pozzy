import Foundation

nonisolated enum APIError: LocalizedError, Equatable, Sendable {
    /// No session, or the session was rejected; the app shows the sign-in screen.
    case signedOut
    case network(String)
    /// The API answered with its error envelope: `{ "error": { "code", "message" } }`.
    case server(code: String, message: String, status: Int)
    case http(Int)
    case decoding(String)

    var errorDescription: String? {
        switch self {
        case .signedOut: "You are signed out."
        case .network(let message): "Could not reach Pozzy. \(message)"
        case .server(_, let message, _): message
        case .http(let status): "The server answered with HTTP \(status)."
        case .decoding(let detail): "Unexpected answer from the server. \(detail)"
        }
    }
}
