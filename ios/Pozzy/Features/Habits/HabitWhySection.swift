import SwiftUI

/// The habit page's Why section (plan 0c): recent weeks as bars you tap to read that week's
/// stars, tags and reasons, so a dip explains itself; how often each check-in reason came up
/// (last 3 months or all time); and the weeks you wrote something, in your own words.
struct HabitWhySection: View {
    let reasons: HabitReasons
    let tint: Color

    @State private var selected: Day?
    @State private var allTime = false
    @State private var showAllAnswers = false

    private var counts: HabitReasons.Counts { allTime ? reasons.counts.all : reasons.counts.recent }

    /// The tapped week, else the latest finished week with something to say, else the latest.
    private var shownWeek: HabitReasons.Week? {
        if let selected, let week = reasons.weeks.first(where: { $0.weekStart == selected }) { return week }
        return reasons.weeks.last { !$0.current && ($0.hasAnswer || $0.rating != nil || !$0.tags.isEmpty) } ?? reasons.weeks.last
    }

    var body: some View {
        Section {
            HabitWeekBars(weeks: reasons.weeks, tint: tint, selected: shownWeek?.weekStart) { week in
                withAnimation(.snappy) { selected = week }
            }
            if let week = shownWeek {
                HabitWeekDetail(week: week)
            }
        } header: {
            HStack { Text("Week by week"); Spacer(); Text("tap a week") }
        }

        Section {
            if reasons.counts.all.isEmpty {
                Text(reasons.asked
                     ? "No reasons yet. Each Sunday's check-in adds what got in the way and what helped."
                     : "Switch on Ask in weekly check-in under Edit, and each Sunday's check-in collects what got in the way and what helped.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                Picker("Period", selection: $allTime) {
                    Text("Last 3 months").tag(false)
                    Text("All time").tag(true)
                }
                .pickerStyle(.segmented)
                if counts.isEmpty {
                    Text("Nothing in the last 3 months.").font(.footnote).foregroundStyle(.secondary)
                }
                reasonGroup("Got in the way", counts.blockers, color: .orange)
                reasonGroup("Helped", counts.helpers, color: .green)
            }
        } header: {
            HStack {
                Text("Why")
                Spacer()
                if counts.weeksAnswered > 0 {
                    Text("\(counts.weeksAnswered) week\(counts.weeksAnswered == 1 ? "" : "s") answered")
                }
            }
        }

        if !reasons.answers.isEmpty {
            Section("In your words") {
                ForEach(showAllAnswers ? reasons.answers : Array(reasons.answers.prefix(4))) { week in
                    HabitAnswerRow(week: week)
                }
                if reasons.answers.count > 4 {
                    Button(showAllAnswers ? "Show fewer" : "Show all \(reasons.answers.count)") {
                        withAnimation { showAllAnswers.toggle() }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func reasonGroup(_ title: String, _ items: [HabitReasons.Count], color: Color) -> some View {
        if !items.isEmpty {
            let top = items.map(\.count).max() ?? 1
            VStack(alignment: .leading, spacing: 8) {
                Text(title).font(.subheadline.weight(.semibold))
                ForEach(items.prefix(6)) { item in
                    HStack(spacing: 10) {
                        Text(item.label)
                            .font(.subheadline)
                            .lineLimit(1)
                            .frame(width: 150, alignment: .leading)
                        ProgressView(value: Double(item.count), total: Double(top))
                            .tint(color)
                        Text("\(item.count)")
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                            .frame(minWidth: 18, alignment: .trailing)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(item.label), \(item.count) week\(item.count == 1 ? "" : "s")")
                }
            }
            .padding(.vertical, 4)
        }
    }
}

/// One bar per week: height is the share done, the running week fainter, a dot under weeks
/// with an answer. Each bar is a button, so the weeks read out one by one.
struct HabitWeekBars: View {
    let weeks: [HabitReasons.Week]
    let tint: Color
    let selected: Day?
    let onSelect: (Day) -> Void

    private let height: CGFloat = 92

    var body: some View {
        HStack(alignment: .bottom, spacing: 6) {
            ForEach(weeks) { week in
                let isSelected = week.weekStart == selected
                Button { onSelect(week.weekStart) } label: {
                    VStack(spacing: 4) {
                        ZStack(alignment: .bottom) {
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(Color.secondary.opacity(isSelected ? 0.16 : 0.07))
                                .frame(height: height)
                            if let rate = week.rate {
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .fill(tint.opacity(isSelected ? 1 : (week.current ? 0.3 : 0.55)))
                                    .frame(height: max(3, height * min(1, rate)))
                            }
                        }
                        Circle()
                            .fill(week.hasAnswer ? Color.primary.opacity(0.55) : Color.clear)
                            .frame(width: 4, height: 4)
                        Text("\(week.weekNumber)")
                            .font(.caption2.weight(isSelected ? .bold : .regular))
                            .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                            .monospacedDigit()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity)
                .accessibilityLabel("Week \(week.weekNumber)\(week.current ? ", so far" : "")")
                .accessibilityValue(barValue(week))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(.vertical, 6)
        .sensoryFeedback(.selection, trigger: selected)
    }

    private func barValue(_ week: HabitReasons.Week) -> String {
        var parts = [ReviewFormat.percent(week.rate).map { "\($0) done" } ?? "nothing counted"]
        if let rating = week.rating { parts.append("rated \(rating) of 5") }
        if week.hasAnswer { parts.append("has an answer") }
        return parts.joined(separator: ", ")
    }
}

/// What one week looked like for this habit: done of due, stars, tags, reasons and the note.
struct HabitWeekDetail: View {
    let week: HabitReasons.Week

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Week \(week.weekNumber)").font(.headline)
                Text(week.rangeLabel).font(.subheadline).foregroundStyle(.secondary)
                Spacer()
                if let percent = ReviewFormat.percent(week.rate) {
                    Text("\(HabitFormat.number(week.done)) of \(HabitFormat.number(week.due)) · \(percent)")
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                }
            }
            if let stars = ReviewFormat.stars(week.rating) {
                Text(stars).foregroundStyle(.yellow).accessibilityLabel("Rated \(week.rating ?? 0) of 5")
            }
            if !week.tags.isEmpty {
                WrapLayout(spacing: 6, lineSpacing: 6) {
                    ForEach(week.tags, id: \.self) { tag in
                        Text(tag)
                            .font(.caption)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.secondary.opacity(0.12), in: .capsule)
                    }
                }
            }
            HabitReasonLines(week: week)
            ForEach(week.flags) { flag in
                Label {
                    Text(flag.text)
                } icon: {
                    Image(systemName: flag.kind.symbol).foregroundStyle(flag.kind.color)
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
            if !week.hasAnswer && week.rating == nil && week.tags.isEmpty {
                Text(week.current ? "This week is still running." : (week.checkedIn ? "No answer for this habit that week." : "No check-in that week."))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

/// "Got in the way: ..." and "Helped: ..." lines and the note, shared by the week detail and
/// the answers list.
struct HabitReasonLines: View {
    let week: HabitReasons.Week

    var body: some View {
        if !week.blockers.isEmpty {
            line("Got in the way", week.blockers, color: .orange)
        }
        if !week.helpers.isEmpty {
            line("Helped", week.helpers, color: .green)
        }
        if let note = week.note, !note.isEmpty {
            Text("“\(note)”").font(.subheadline).italic()
        }
    }

    private func line(_ title: String, _ reasons: [ReviewReason], color: Color) -> some View {
        Text("\(Text(title + ":").foregroundStyle(color).fontWeight(.semibold)) \(reasons.map(\.label).joined(separator: ", "))")
            .font(.subheadline)
    }
}

/// One answered week in the "In your words" list.
struct HabitAnswerRow: View {
    let week: HabitReasons.Week

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text("Week \(week.weekNumber)").font(.subheadline.weight(.semibold))
                Text(week.rangeLabel).font(.caption).foregroundStyle(.secondary)
                Spacer()
                if let percent = ReviewFormat.percent(week.rate) {
                    Text(percent).font(.caption.weight(.semibold)).foregroundStyle(.secondary).monospacedDigit()
                }
            }
            HabitReasonLines(week: week)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}
