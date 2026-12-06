import Foundation

/// Where the app talks to. Release builds read only Info.plist (filled from Secrets.xcconfig);
/// debug builds may override the API base and inject a token from the launch environment so
/// the Simulator can run against the local stack without touching production.
nonisolated struct AppConfig: Sendable {
    let apiBase: URL
    let supabaseURL: URL
    let supabaseAnonKey: String
    let devToken: String?

    static func load(bundle: Bundle = .main, environment: [String: String] = ProcessInfo.processInfo.environment) -> AppConfig {
        func plist(_ key: String) -> String { (bundle.object(forInfoDictionaryKey: key) as? String) ?? "" }
        var api = plist("PozzyAPIBase")
        var token: String?
        #if DEBUG
        if let override = environment["POZZY_API_BASE"], !override.isEmpty { api = override }
        if let dev = environment["POZZY_DEV_TOKEN"], !dev.isEmpty { token = dev }
        #endif
        guard let apiURL = URL(string: api), apiURL.scheme != nil,
              let supabase = URL(string: plist("PozzySupabaseURL")), supabase.scheme != nil
        else {
            preconditionFailure("Pozzy config missing: copy ios/Config/Secrets.example.xcconfig to Secrets.xcconfig and fill it in")
        }
        return AppConfig(apiBase: apiURL, supabaseURL: supabase, supabaseAnonKey: plist("PozzySupabaseAnonKey"), devToken: token)
    }
}
