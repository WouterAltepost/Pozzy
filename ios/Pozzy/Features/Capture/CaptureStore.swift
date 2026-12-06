import Foundation
import Observation

/// The capture inbox and the capture flow: store the text first (so it is safe even if the
/// proposal fails), ask for a proposal (Claude, or the rule parser with AI off), then confirm
/// or discard. Nothing is created until confirm.
@Observable
final class CaptureStore {
    private(set) var items: [CaptureItem] = []
    private(set) var hasLoaded = false
    private(set) var isLoading = false
    var errorMessage: String?

    @ObservationIgnored private let api: API

    init(api: API) {
        self.api = api
    }

    var inbox: [CaptureItem] { items.filter { $0.status == .new } }
    var handled: [CaptureItem] { items.filter { $0.status != .new } }

    func capture(id: String) -> CaptureItem? { items.first { $0.id == id } }

    func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            items = try await api.get("/api/captures")
            hasLoaded = true
            errorMessage = nil
        } catch is CancellationError {
        } catch APIError.signedOut {
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Stores the text, then asks for a proposal. A failed proposal keeps the capture in the
    /// inbox and comes back as `proposalError`; only a failed store throws.
    func submit(_ text: String) async throws -> (capture: CaptureItem, proposalError: String?) {
        let created: CaptureItem = try await api.send(.post, "/api/captures", body: CaptureCreateBody(text: text))
        replace(created)
        announce()
        do {
            let processed = try await process(created.id)
            return (processed, nil)
        } catch is CancellationError {
            return (created, nil)
        } catch {
            return (created, error.localizedDescription)
        }
    }

    func process(_ id: String) async throws -> CaptureItem {
        let processed: CaptureItem = try await api.send(.post, "/api/captures/\(id)/process", body: CaptureEmptyBody())
        replace(processed)
        announce()
        return processed
    }

    func confirm(_ id: String, draft: CaptureDraft) async throws -> CaptureConfirmResult {
        let result: CaptureConfirmResult = try await api.send(.post, "/api/captures/\(id)/confirm", body: draft.confirmBody)
        replace(result.capture)
        NotificationCenter.default.post(name: .captureCreatedRecord, object: draft.kind)
        announce()
        return result
    }

    func discard(_ id: String) async throws -> CaptureItem {
        let discarded: CaptureItem = try await api.send(.post, "/api/captures/\(id)/discard", body: CaptureEmptyBody())
        replace(discarded)
        announce()
        return discarded
    }

    func delete(_ id: String) async throws {
        let _: Ignored = try await api.send(.delete, "/api/captures/\(id)")
        items.removeAll { $0.id == id }
        announce()
    }

    private func announce() {
        NotificationCenter.default.post(name: .captureInboxChanged, object: self)
    }

    private func replace(_ capture: CaptureItem) {
        if let index = items.firstIndex(where: { $0.id == capture.id }) {
            items[index] = capture
        } else {
            items.insert(capture, at: 0)
        }
    }
}
