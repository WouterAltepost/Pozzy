import SwiftUI

/// One block of a note's markdown. Lines become blocks here; the text inside a block (bold,
/// italic, code, links) is left to `AttributedString(markdown:)`.
nonisolated enum NoteMarkdownBlock: Hashable, Sendable {
    case heading(level: Int, text: String)
    case bullet(text: String)
    case numbered(number: String, text: String)
    case task(done: Bool, text: String)
    case quote(text: String)
    case code(text: String)
    case paragraph(text: String)
    case gap
}

/// The same small markdown the web app renders: headings, lists, bold, italic, code and links,
/// plus checkboxes, quotes and fenced code. Plain line rules, so a half-typed note never fails.
nonisolated enum NoteMarkdown {
    static func blocks(_ text: String) -> [NoteMarkdownBlock] {
        var blocks: [NoteMarkdownBlock] = []
        var code: [String]?
        for raw in text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("```") {
                if let lines = code {
                    blocks.append(.code(text: lines.joined(separator: "\n")))
                    code = nil
                } else {
                    code = []
                }
                continue
            }
            if code != nil {
                code?.append(raw)
                continue
            }
            if line.isEmpty {
                if let last = blocks.last, last != .gap { blocks.append(.gap) }
                continue
            }
            if let match = line.wholeMatch(of: /(#{1,6})\s+(.*)/) {
                blocks.append(.heading(level: match.1.count, text: String(match.2)))
            } else if let match = line.wholeMatch(of: /[-*+]\s+\[([ xX])\]\s*(.*)/) {
                blocks.append(.task(done: match.1 != " ", text: String(match.2)))
            } else if let match = line.wholeMatch(of: /[-*+]\s+(.*)/) {
                blocks.append(.bullet(text: String(match.1)))
            } else if let match = line.wholeMatch(of: /(\d+)[.)]\s+(.*)/) {
                blocks.append(.numbered(number: String(match.1), text: String(match.2)))
            } else if let match = line.wholeMatch(of: />\s?(.*)/) {
                blocks.append(.quote(text: String(match.1)))
            } else {
                blocks.append(.paragraph(text: line))
            }
        }
        if let lines = code { blocks.append(.code(text: lines.joined(separator: "\n"))) }
        while blocks.last == .gap { blocks.removeLast() }
        return blocks
    }

    /// Bold, italic, code and links inside one line. Falls back to the plain text.
    static func inline(_ text: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace, failurePolicy: .returnPartiallyParsedIfPossible)
        return (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
    }
}

/// A note rendered from its markdown blocks.
struct NoteMarkdownView: View {
    let text: String

    var body: some View {
        let blocks = NoteMarkdown.blocks(text)
        VStack(alignment: .leading, spacing: 6) {
            if blocks.isEmpty {
                Text("Nothing to preview yet.")
                    .foregroundStyle(.secondary)
            }
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                view(for: block)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .textSelection(.enabled)
    }

    @ViewBuilder
    private func view(for block: NoteMarkdownBlock) -> some View {
        switch block {
        case .heading(let level, let text):
            Text(NoteMarkdown.inline(text))
                .font(level == 1 ? .title2.bold() : level == 2 ? .title3.bold() : .headline)
                .padding(.top, 6)
        case .bullet(let text):
            listItem(marker: Text("•"), text: text)
        case .numbered(let number, let text):
            listItem(marker: Text("\(number).").monospacedDigit(), text: text)
        case .task(let done, let text):
            listItem(marker: Text(Image(systemName: done ? "checkmark.circle.fill" : "circle")).foregroundStyle(done ? Color.accentColor : Color.secondary), text: text)
        case .quote(let text):
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(.secondary.opacity(0.5))
                    .frame(width: 3)
                Text(NoteMarkdown.inline(text))
                    .foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
        case .code(let text):
            Text(text)
                .font(.callout.monospaced())
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.fill.tertiary, in: .rect(cornerRadius: 8))
        case .paragraph(let text):
            Text(NoteMarkdown.inline(text))
        case .gap:
            Color.clear.frame(height: 4)
        }
    }

    private func listItem(marker: Text, text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            marker
                .frame(minWidth: 14, alignment: .trailing)
            Text(NoteMarkdown.inline(text))
        }
        .padding(.leading, 4)
    }
}
