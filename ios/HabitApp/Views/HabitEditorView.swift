import SwiftData
import SwiftUI

/// 習慣の追加・編集（3案共通）。名前・時刻・曜日と、期間（開始日と終わり方）。
struct HabitEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    /// nil なら新規追加
    let habit: Habit?

    @State private var name = ""
    @State private var time = Calendar.current.date(bySettingHour: 7, minute: 0, second: 0, of: .now) ?? .now
    @State private var weekdays: Set<Int> = Set(1...7)
    @State private var startDate = Calendar.current.startOfDay(for: .now)
    @State private var endMode: HabitEndMode = .never
    @State private var endDate = Calendar.current.date(byAdding: .month, value: 1,
                                                       to: Calendar.current.startOfDay(for: .now)) ?? .now
    @State private var endCount = 30

    var body: some View {
        NavigationStack {
            Form {
                Section("名前") {
                    TextField("例：本を10ページ読む", text: $name)
                }
                Section {
                    DatePicker("通知する時刻", selection: $time, displayedComponents: .hourAndMinute)
                } footer: {
                    Text("完了したかどうかに関係なく、この時刻に通知します。")
                }
                Section("曜日") {
                    WeekdayPicker(selection: $weekdays)
                }
                Section {
                    DatePicker("開始日", selection: $startDate, displayedComponents: .date)
                    Picker("終わり", selection: $endMode) {
                        ForEach(HabitEndMode.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    switch endMode {
                    case .never:
                        EmptyView()
                    case .onDay:
                        DatePicker("最後の日", selection: $endDate, in: startDate..., displayedComponents: .date)
                    case .afterCount:
                        Stepper(value: $endCount, in: 1...999) {
                            HStack {
                                Text("回数")
                                Spacer()
                                TextField("回数", value: $endCount, format: .number)
                                    .keyboardType(.numberPad)
                                    .multilineTextAlignment(.trailing)
                                    .frame(width: 64)
                                Text("回")
                            }
                        }
                    }
                } header: {
                    Text("期間")
                } footer: {
                    Text(periodNote)
                }
                if habit != nil {
                    Section {
                        Button("この習慣を削除", role: .destructive, action: delete)
                    }
                }
            }
            .navigationTitle(habit == nil ? "習慣を追加" : "習慣を編集")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("やめる") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存", action: save)
                        .disabled(!canSave)
                }
            }
            .onAppear(perform: load)
        }
    }

    private var canSave: Bool {
        guard !name.trimmingCharacters(in: .whitespaces).isEmpty, !weekdays.isEmpty else { return false }
        switch endMode {
        case .never: return true
        case .onDay: return DayKey.make(endDate) >= DayKey.make(startDate)
        case .afterCount: return endCount >= 1
        }
    }

    private var end: HabitSchedule.End {
        switch endMode {
        case .never: .never
        case .onDay: .onDay(DayKey.make(endDate))
        case .afterCount: .afterCount(max(1, endCount))
        }
    }

    /// 期間の下に出す説明。最後の日が決まるときはその日も出す。
    private var periodNote: String {
        let base = "開始日より前の日は、記録・達成率・連続日数に数えません。"
        guard !weekdays.isEmpty else { return base }
        let schedule = HabitSchedule(weekdays: weekdays, startKey: DayKey.make(startDate), end: end)
        switch endMode {
        case .never:
            return base
        case .onDay:
            let total = schedule.lastKey.map {
                schedule.scheduledCount(fromKey: schedule.startKey, throughKey: $0)
            } ?? 0
            return base + "最後の日の次の日から、今日の画面と通知に出なくなります（予定日は全部で\(total)回）。"
        case .afterCount:
            let last = schedule.lastKey.flatMap { DayKey.date(from: $0) }?
                .formatted(.dateTime.year().month().day().weekday()) ?? "—"
            return base + "選んだ曜日の予定日を\(max(1, endCount))回数えたところで終わります（完了しなかった日も1回）。この設定だと最後の日は \(last) です。"
        }
    }

    private func load() {
        guard let habit else { return }
        name = habit.name
        time = Calendar.current.date(bySettingHour: habit.reminderHour, minute: habit.reminderMinute,
                                     second: 0, of: .now) ?? time
        weekdays = Set(habit.weekdays)
        if let start = DayKey.date(from: habit.effectiveStartKey) { startDate = start }
        endMode = habit.endMode
        if let key = habit.endDayKey, let date = DayKey.date(from: key) { endDate = date }
        if let count = habit.endCount, count > 0 { endCount = count }
    }

    private func save() {
        let c = Calendar.current.dateComponents([.hour, .minute], from: time)
        let target: Habit
        if let habit {
            target = habit
        } else {
            target = Habit(name: "", hour: 0, minute: 0)
            context.insert(target)
        }
        target.name = name.trimmingCharacters(in: .whitespaces)
        target.reminderHour = c.hour ?? 7
        target.reminderMinute = c.minute ?? 0
        target.weekdays = weekdays.sorted()
        target.startDayKey = DayKey.make(startDate)
        target.endMode = endMode
        // 選んでいない側の値も残しておく（切り替え直したときに前の値が出るように）
        if endMode == .onDay { target.endDayKey = DayKey.make(max(endDate, startDate)) }
        if endMode == .afterCount { target.endCount = max(1, endCount) }
        try? context.save()
        NotificationScheduler.schedule(target)
        dismiss()
    }

    private func delete() {
        guard let habit else { return }
        NotificationScheduler.cancel(habitID: habit.id)
        context.delete(habit)
        try? context.save()
        dismiss()
    }
}

/// 日〜土のトグル
struct WeekdayPicker: View {
    @Binding var selection: Set<Int>
    private let symbols = Calendar.current.veryShortWeekdaySymbols   // 日本語環境なら 日 月 火 …

    var body: some View {
        HStack {
            ForEach(1...7, id: \.self) { weekday in
                let on = selection.contains(weekday)
                Button {
                    if on { selection.remove(weekday) } else { selection.insert(weekday) }
                } label: {
                    Text(symbols[weekday - 1])
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(on ? Color.accentColor : Color.secondary.opacity(0.15),
                                    in: RoundedRectangle(cornerRadius: 10))
                        .foregroundStyle(on ? Color.white : Color.primary)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}
