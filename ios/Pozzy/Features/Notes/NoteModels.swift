import Foundation

/// A note: title, markdown body, an optional area, tags and a pin. Pinned notes sort first, then
/// the most recently changed.
nonisolated struct NoteItem: Decodable, Identifiable, Hashable, Sendable {
    let id: String
    var title: String
    var body: String
    var areaId: String?
    var tags: [String]
    var pinned: Bool
    let createdAt: Date?
    var updatedAt: Date?
}

/// Pushing a note pushes its id, so the detail always shows the store's latest copy.
nonisolated struct NoteRoute: Hashable, Sendable {
    let id: String
}

/// Create and full edit. `area_id` is always sent, as null when there is none, so an edit can
/// take a note out of its area.
nonisolated struct NoteBody: Encodable, Sendable {
    let title: String
    let body: String
    let areaId: String?
    let tags: [String]
    let pinned: Bool

    private enum CodingKeys: String, CodingKey {
        case title, body, areaId, tags, pinned
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(title, forKey: .title)
        try container.encode(body, forKey: .body)
        if let areaId { try container.encode(areaId, forKey: .areaId) } else { try container.encodeNil(forKey: .areaId) }
        try container.encode(tags, forKey: .tags)
        try container.encode(pinned, forKey: .pinned)
    }
}

nonisolated struct NotePinBody: Encodable, Sendable {
    let pinned: Bool
}

/// The list filters the web app has: search, area and tag.
nonisolated struct NoteFilters: Equatable, Sendable {
    var search = ""
    var areaId: String?
    var tag: String?

    var activeCount: Int { (areaId == nil ? 0 : 1) + (tag == nil ? 0 : 1) }

    var query: [String: String] {
        var query: [String: String] = [:]
        if let areaId { query["area_id"] = areaId }
        if let tag { query["tag"] = tag }
        let text = search.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty { query["q"] = text }
        return query
    }
}
