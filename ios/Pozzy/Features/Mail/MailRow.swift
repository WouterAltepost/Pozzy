import SwiftUI

/// One email in the inbox, as an Apple Mail cell: a dot in the account's colour (filled while
/// unhandled, a ring once handled), sender and date, subject and account, the summary, then the
/// priority, category and reply badges.
struct MailRow: View {
    let email: MailMessage

    private var accountColor: Color { Color(hex: email.account?.color) ?? .secondary }
    private var priority: MailPriority { MailPriority(rawValue: email.priority) ?? .normal }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Circle()
                .strokeBorder(accountColor, lineWidth: email.handled ? 1.5 : 0)
                .background(Circle().fill(email.handled ? Color.clear : accountColor))
                .frame(width: 10, height: 10)
                .padding(.top, 6)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(email.sender)
                        .font(email.handled ? .body : .body.weight(.semibold))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Text(MailFormat.when(email.date))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                        .fixedSize()
                }
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(email.subjectText)
                        .font(.subheadline)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    if let account = email.account {
                        Text(account.label)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(accountColor)
                            .lineLimit(1)
                            .fixedSize()
                    }
                }
                if !email.preview.isEmpty {
                    Text(email.preview)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                badges
                    .padding(.top, 2)
            }
        }
        .padding(.vertical, 2)
        .opacity(email.handled ? 0.75 : 1)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
    }

    private var badges: some View {
        MailWrapLayout {
            MailBadge(text: priority.badge, tint: MailFormat.priorityTint(email.priority))
            MailBadge(text: MailFormat.categoryTitle(email.category))
            if email.needsReply {
                MailBadge(text: "Needs reply", tint: .blue)
            }
            if email.hasAttachments {
                Image(systemName: "paperclip")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize()
            }
            if email.handled {
                Label("Handled", systemImage: "checkmark")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.green)
                    .labelStyle(.titleAndIcon)
                    .fixedSize()
            }
        }
    }

    private var accessibilityText: String {
        var parts = [email.sender, email.subjectText, MailFormat.when(email.date)]
        if let account = email.account { parts.append(account.label) }
        parts.append(priority.title)
        parts.append(MailFormat.categoryTitle(email.category))
        if email.needsReply { parts.append("Needs reply") }
        if email.hasAttachments { parts.append("Attachment") }
        if email.handled { parts.append("Handled") }
        return parts.joined(separator: ", ")
    }
}
