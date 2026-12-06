import SwiftUI

/// One note in the list, as in Notes: the title, then the date and the start of the text, then
/// the area and tags when it has them.
struct NoteRow: View {
    let note: NoteItem
    @Environment(AreasStore.self) private var areas

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                if note.pinned {
                    Image(systemName: "pin.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .accessibilityLabel("Pinned")
                }
                Text(note.title)
                    .font(.headline)
                    .lineLimit(1)
            }
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(NoteFormat.shortDate(note.updatedAt))
                    .foregroundStyle(.primary.opacity(0.75))
                    .monospacedDigit()
                    .fixedSize()
                Text(NoteFormat.preview(note.body))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .font(.subheadline)
            if note.areaId != nil || !note.tags.isEmpty {
                HStack(spacing: 8) {
                    if let area = areas.area(note.areaId) {
                        AreaLabel(name: area.name, color: areas.color(area.id))
                            .fixedSize()
                    }
                    if !note.tags.isEmpty {
                        Text(note.tags.map { "#" + $0 }.joined(separator: " "))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}
