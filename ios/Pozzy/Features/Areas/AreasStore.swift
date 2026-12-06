import SwiftUI
import Observation

/// A life area (Study, Work, Personal, Health). Its colour is data from the database.
nonisolated struct Area: Decodable, Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let color: String
    let sortOrder: Int
}

/// The four areas, loaded once after sign in and shared by every module through the environment:
/// `@Environment(AreasStore.self) private var areas`.
@Observable
final class AreasStore {
    private(set) var areas: [Area] = []
    @ObservationIgnored private let api: API

    init(api: API) { self.api = api }

    func load() async {
        if let loaded: [Area] = try? await api.get("/api/areas") {
            areas = loaded.sorted { $0.sortOrder < $1.sortOrder }
        }
    }

    func area(_ id: String?) -> Area? {
        guard let id else { return nil }
        return areas.first { $0.id == id }
    }

    func color(_ id: String?) -> Color {
        Color(hex: area(id)?.color) ?? .secondary
    }
}

/// A small dot plus name in the area's colour, for list rows and meta lines.
struct AreaLabel: View {
    let name: String
    let color: Color

    var body: some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(name)
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
    }
}
