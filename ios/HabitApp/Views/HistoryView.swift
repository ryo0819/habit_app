import SwiftData
import SwiftUI

/// 「記録」ページ（案Aから）。月のカレンダーで過去を見返し、日付を選ぶとその日の習慣を付け直せる。
/// 今日より先の日は予定を見るだけで、完了は付けられない。
struct HistoryView: View {
    @Query(filter: #Predicate<Habit> { !$0.isArchived },
           sort: [SortDescriptor(\Habit.reminderHour), SortDescriptor(\Habit.reminderMinute)])
    private var habits: [Habit]
    @Query private var logs: [HabitLog]

    @State private var month = DayKey.startOfMonth(.now)
    @State private var selected = Calendar.current.startOfDay(for: .now)
    @State private var editing: Habit?

    var body: some View {
        let done = logs.doneDayKeys()
        let dayKey = DayKey.make(selected)
        // 開始日より前・終わった後の習慣は、その日の記録に出さない
        let dayHabits = habits.filter { $0.isScheduled(on: selected) }
        let today = Calendar.current.startOfDay(for: .now)
        let isFuture = selected > today
        NavigationStack {
            List {
                Section {
                    MonthGrid(month: $month, selected: $selected) { day in
                        let scheduled = habits.filter { $0.isScheduled(on: day) }
                        guard !scheduled.isEmpty else { return nil }
                        let key = DayKey.make(day)
                        let count = scheduled.filter { done[$0.id]?.contains(key) ?? false }.count
                        return Double(count) / Double(scheduled.count)
                    }
                }
                Section {
                    ForEach(dayHabits) { HabitRow(habit: $0, dayKey: dayKey, isFuture: isFuture) }
                } header: {
                    let title = selected.formatted(.dateTime.month().day().weekday())
                    if dayHabits.isEmpty {
                        Text("\(title) は管理する習慣がありません")
                    } else if isFuture {
                        Text("\(title) の予定（\(dayHabits.count)件）")
                    } else {
                        Text("\(title) の記録（\(dayHabits.filter { done[$0.id]?.contains(dayKey) ?? false }.count) / \(dayHabits.count)）")
                    }
                }
                if !habits.isEmpty {
                    Section {
                        ForEach(habits) { habit in
                            Button { editing = habit } label: {
                                ProgressRow(habit: habit,
                                            progress: habit.schedule().progress(doneKeys: done[habit.id] ?? [],
                                                                                today: today))
                            }
                            .buttonStyle(.plain)
                        }
                    } header: {
                        Text("習慣ごとの続き具合")
                    } footer: {
                        Text("開始日から今日までの予定日で数えます。タップすると期間や曜日を変えられます。")
                    }
                }
            }
            .navigationTitle("記録")
            .menuToolbar()
            .sheet(item: $editing) { HabitEditorView(habit: $0) }
        }
    }
}

/// 習慣ごとの達成率・連続・残り
struct ProgressRow: View {
    let habit: Habit
    let progress: HabitProgress

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(habit.name)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text(badge)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(progress.status == .active ? Color.accentColor : Color.secondary)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var badge: String {
        switch progress.status {
        case .notStarted: return "開始前"
        case .finished: return "終了"
        case .active:
            guard let rate = progress.rate else { return "—" }
            return "\(Int((rate * 100).rounded()))%"
        }
    }

    private var detail: String {
        let schedule = habit.schedule()
        var parts: [String] = []
        switch progress.status {
        case .notStarted:
            parts.append("\(Self.dayText(schedule.startKey)) から")
        case .active, .finished:
            parts.append("達成 \(progress.doneSoFar)/\(progress.scheduledSoFar)日")
            if progress.status == .finished, let rate = progress.rate {
                parts.append("\(Int((rate * 100).rounded()))%")
            } else {
                parts.append("連続 \(progress.streak)日")
            }
        }
        if progress.status != .finished {
            switch schedule.end {
            case .never: break
            case .onDay(let key): parts.append("\(Self.dayText(key)) まで")
            case .afterCount: if let remaining = progress.remaining { parts.append("あと \(remaining)回") }
            }
        }
        return parts.joined(separator: "・")
    }

    private static func dayText(_ key: String) -> String {
        DayKey.date(from: key)?.formatted(.dateTime.month().day()) ?? key
    }
}

/// 1行。タップで完了・取り消し。過去の日付を渡せば、その日を付け直せる。
/// 今日より先の日（isFuture）は予定として見せるだけで、押せない。
struct HabitRow: View {
    @Environment(\.modelContext) private var context
    let habit: Habit
    let dayKey: String
    let isFuture: Bool

    var body: some View {
        let done = habit.isDone(on: dayKey)
        Button {
            HabitStore(context: context).toggle(habit, on: dayKey)
        } label: {
            HStack(spacing: 12) {
                if !isFuture {
                    Image(systemName: done ? "checkmark.circle.fill" : "circle")
                        .font(.title2)
                        .foregroundStyle(done ? Color.accentColor : Color.secondary)
                }
                Text(habit.name)
                    .strikethrough(done)
                    .foregroundStyle(done ? .secondary : .primary)
                Spacer()
                Text(habit.timeText).monospacedDigit().foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isFuture)
        .accessibilityAddTraits(done ? .isSelected : [])
    }
}
