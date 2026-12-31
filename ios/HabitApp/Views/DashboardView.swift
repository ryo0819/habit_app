import SwiftData
import SwiftUI

/// トップのダッシュボード。上に今年の残りと目標の日までを並べ、下に今日の食事と今日の習慣。
struct DashboardView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Environment(AppRouter.self) private var router
    @Query(filter: #Predicate<Habit> { !$0.isArchived },
           sort: [SortDescriptor(\Habit.reminderHour), SortDescriptor(\Habit.reminderMinute)])
    private var habits: [Habit]
    @Query private var logs: [HabitLog]
    @Query(sort: \CountdownTarget.dayKey) private var targets: [CountdownTarget]
    @Query private var mealEntries: [MealEntry]
    @Query(sort: \MealProfile.updatedAt, order: .reverse) private var mealProfiles: [MealProfile]

    @State private var now = Date.now

    var body: some View {
        let today = Calendar.current.startOfDay(for: now)
        let dayKey = DayKey.make(today)
        let todays = habits.filter { $0.isScheduled(on: today) }
        let doneIDs = Set(logs.filter { $0.dayKey == dayKey }.compactMap { $0.habit?.id })
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text(today.formatted(.dateTime.month().day().weekday()))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    HStack(alignment: .top, spacing: 12) {
                        yearCard(CountdownMath.year(of: today))
                        targetCard(today: today)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    mealSummaryCard(mealEntries.filter { $0.dayKey == dayKey })
                    habitsCard(todays, doneIDs: doneIDs, dayKey: dayKey)
                }
                .padding(20)
            }
            .background(CountdownPalette.background)
            .navigationTitle("ダッシュボード")
            .menuToolbar()
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)
                .receive(on: DispatchQueue.main)) { _ in now = .now }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { now = .now }
            }
        }
    }

    private func yearCard(_ year: YearProgress) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("今年の残り").font(.footnote).foregroundStyle(.secondary)
            Text(verbatim: "\(year.left)日")
                .font(.system(size: 34, weight: .bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Spacer(minLength: 0)
            ProgressBar(fraction: year.fraction)
        }
        .dashboardCard()
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func targetCard(today: Date) -> some View {
        if let next = nextTarget(from: today) {
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: "\(next.title)まで")
                    .font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                Text(CountdownMath.label(daysLeft: CountdownMath.days(from: today, to: next.date)))
                    .font(.system(size: 34, weight: .bold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Spacer(minLength: 0)
                Text(next.date.formatted(.dateTime.year().month().day()))
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .dashboardCard()
            .accessibilityElement(children: .combine)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Text("目標の日").font(.footnote).foregroundStyle(.secondary)
                Text("まだありません").font(.headline)
                Spacer(minLength: 0)
                Button("追加する") { router.go(to: .countdown) }
                    .font(.footnote.weight(.semibold))
                    .frame(minHeight: 44)
            }
            .dashboardCard()
        }
    }

    /// 今日か、これから来る目標の日のうち、いちばん近いもの
    private func nextTarget(from today: Date) -> (title: String, date: Date)? {
        for target in targets {
            if let date = target.date, CountdownMath.days(from: today, to: date) >= 0 {
                return (target.title, date)
            }
        }
        return nil
    }

    /// 今日の食事。残りのカロリーとたんぱく質。タップで食事のページへ
    private func mealSummaryCard(_ entries: [MealEntry]) -> some View {
        let sum = entries.map(\.total).total()
        let target = MealTargetPlan(mealProfiles.first?.values ?? .placeholder).target
        let left = target.kcal - sum.kcal
        return Button { router.go(to: .meal) } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("今日の食事").font(.subheadline).foregroundStyle(.secondary)
                    Spacer()
                    Text(verbatim: left < 0 ? "+\(MealNumber.whole(-left))kcal" : "あと\(MealNumber.whole(left))kcal")
                        .font(.subheadline.weight(.medium))
                        .monospacedDigit()
                }
                Text(MealAdvice.text(sum: sum, target: target, isPast: false, hasEntries: !entries.isEmpty))
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(18)
            .background(CountdownPalette.card, in: RoundedRectangle(cornerRadius: 20))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("食事のページを開く")
    }

    private func habitsCard(_ todays: [Habit], doneIDs: Set<UUID>, dayKey: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("今日の習慣").font(.subheadline).foregroundStyle(.secondary)
                Spacer()
                if !todays.isEmpty {
                    Text("\(todays.filter { doneIDs.contains($0.id) }.count) / \(todays.count) 完了")
                        .font(.subheadline.weight(.medium))
                }
            }
            if todays.isEmpty {
                Text(habits.isEmpty ? "習慣はまだありません。" : "今日の習慣はありません。")
                    .foregroundStyle(.secondary)
                Button("習慣のページを開く") { router.go(to: .habits) }
                    .frame(minHeight: 44)
            } else {
                ForEach(todays) { habit in
                    let done = doneIDs.contains(habit.id)
                    Button {
                        HabitStore(context: context).toggle(habit, on: dayKey)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: done ? "checkmark.circle.fill" : "circle")
                                .font(.title3)
                                .foregroundStyle(done ? CountdownPalette.accent : Color.secondary)
                            Text(habit.name)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text(habit.timeText)
                                .font(.footnote).monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(done ? .isSelected : [])
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(CountdownPalette.card, in: RoundedRectangle(cornerRadius: 20))
    }
}

private extension View {
    func dashboardCard() -> some View {
        padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(CountdownPalette.card, in: RoundedRectangle(cornerRadius: 20))
    }
}
