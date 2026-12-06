import SwiftUI

/// One line of the day list, as in Calendar's list view: the times on the left, a coloured bar,
/// the title and the location. The bar says what the item is: blue for an event, grey for an
/// occurrence of a recurring event, green for a task's event, a green outline for a scheduled
/// task that is not on iCloud yet.
struct AgendaItemRow: View {
    let item: AgendaDayItem
    @ScaledMetric(relativeTo: .subheadline) private var timeWidth: CGFloat = 50

    var body: some View {
        let lines = item.timeLines
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .trailing, spacing: 2) {
                Text(lines.top)
                    .foregroundStyle(item.isAllDay ? .secondary : .primary)
                if !lines.bottom.isEmpty {
                    Text(lines.bottom).foregroundStyle(.secondary)
                }
            }
            .font(.subheadline)
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(width: timeWidth, alignment: .trailing)

            AgendaKindBar(kind: item.kind)
                .frame(width: 4)
                .frame(maxHeight: .infinity)

            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(.body)
                    .lineLimit(2)
                if !item.meta.isEmpty {
                    HStack(spacing: 4) {
                        if item.kind == .recurring {
                            Image(systemName: "repeat").imageScale(.small)
                        }
                        Text(item.meta).lineLimit(1)
                    }
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        let lines = item.timeLines
        let when = item.isAllDay ? "All day" : "\(lines.top) \(lines.bottom)"
        return [item.title, when, item.meta].filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

struct AgendaKindBar: View {
    let kind: AgendaItemKind

    var body: some View {
        switch kind {
        case .task:
            Capsule().strokeBorder(Color.green, lineWidth: 1.5)
        default:
            Capsule().fill(AgendaKindBar.color(kind))
        }
    }

    static func color(_ kind: AgendaItemKind) -> Color {
        switch kind {
        case .event: .blue
        case .recurring: .gray
        case .linked, .task: .green
        }
    }
}

/// The red line with the time between the past and the coming items of today.
struct AgendaNowLine: View {
    let now: Date
    @ScaledMetric(relativeTo: .subheadline) private var timeWidth: CGFloat = 50

    var body: some View {
        HStack(spacing: 6) {
            Text(AgendaFormat.time(now))
                .font(.caption.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.red)
                .frame(width: timeWidth, alignment: .trailing)
            Circle().fill(Color.red).frame(width: 7, height: 7)
            Rectangle().fill(Color.red).frame(height: 1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Now, \(AgendaFormat.time(now))")
    }
}
