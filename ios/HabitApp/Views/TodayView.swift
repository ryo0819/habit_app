import SwiftData
import SwiftUI

/// 「習慣」ページ（もとの「今日」タブ、案Bから）。上の週の帯か一覧の左右のスワイプで日を選び、時刻順のタイムラインで完了を付ける。
/// 今日より先の日は予定を見るだけで、完了は付けられない。
struct TodayView: View {
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<Habit> { !$0.isArchived },
           sort: [SortDescriptor(\Habit.reminderHour), SortDescriptor(\Habit.reminderMinute)])
    private var habits: [Habit]
    @Query private var logs: [HabitLog]

    @State private var selected = Calendar.current.startOfDay(for: .now)
    @State private var showingNew = false
    @State private var editing: Habit?
    @State private var slide = DaySlide()
    @State private var isSwiping = false

    var body: some View {
        let done = logs.doneDayKeys()
        let dayKey = DayKey.make(selected)
        // 開始日より前・終わった後の習慣は出さない
        let todays = habits.filter { $0.isScheduled(on: selected) }
        let isFuture = selected > Calendar.current.startOfDay(for: .now)
        NavigationStack {
            VStack(spacing: 0) {
                WeekStripView(selected: $selected) { day in
                    let scheduled = habits.filter { $0.isScheduled(on: day) }
                    guard !scheduled.isEmpty else { return nil }
                    let key = DayKey.make(day)
                    let count = scheduled.filter { done[$0.id]?.contains(key) ?? false }.count
                    return Double(count) / Double(scheduled.count)
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 8)
                List {
                    Section {
                        ForEach(todays) { habit in
                            TimelineRow(habit: habit, done: done[habit.id]?.contains(dayKey) ?? false,
                                        isFuture: isFuture) {
                                // スワイプした指の下の習慣が、完了に変わらないようにする
                                guard !isSwiping else { return }
                                HabitStore(context: context).toggle(habit, on: dayKey)
                            }
                            // 左右のスワイプは日の移動に使うので、編集は長押しで出す
                            .contextMenu {
                                Button("編集", systemImage: "pencil") { editing = habit }
                            }
                            .listRowSeparator(.hidden)
                        }
                    } header: {
                        if isFuture {
                            Text("予定 \(todays.count)件")
                        } else {
                            Text("\(todays.filter { done[$0.id]?.contains(dayKey) ?? false }.count) / \(todays.count) 完了")
                        }
                    }
                }
                .listStyle(.plain)
                .overlay {
                    if habits.isEmpty {
                        ContentUnavailableView("習慣がありません", systemImage: "checklist",
                                               description: Text("右上の＋から追加してください"))
                    } else if todays.isEmpty {
                        ContentUnavailableView("この日の習慣はありません", systemImage: "calendar",
                                               description: Text("曜日・開始日・終わりの設定で、この日は対象外です"))
                    }
                }
                .modifier(DaySlideEffect(slide: slide))
                .onHorizontalSwipe(isSwiping: $isSwiping, perform: moveDay)
            }
            .navigationTitle(title)
            .menuToolbar()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                Button { showingNew = true } label: { Image(systemName: "plus") }
                    .accessibilityLabel("習慣を追加")
            }
            .sheet(isPresented: $showingNew) { HabitEditorView(habit: nil) }
            .sheet(item: $editing) { HabitEditorView(habit: $0) }
            // 日付が変わったら今日に戻す
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
                selected = Calendar.current.startOfDay(for: .now)
            }
        }
    }

    /// 左へスワイプすると次の日、右へスワイプすると前の日
    private func moveDay(_ direction: SwipeDirection) {
        selected = DayKey.shift(selected, by: direction == .left ? 1 : -1)
        slide = DaySlide(count: slide.count + 1, startX: direction == .left ? 80 : -80)
    }

    private var title: String {
        let text = selected.formatted(.dateTime.month().day().weekday())
        return Calendar.current.isDateInToday(selected) ? "\(text) 今日" : text
    }
}

/// スワイプで日を移した回数と、次の一覧が滑り込み始める横の位置
private struct DaySlide: Equatable {
    var count = 0
    var startX: CGFloat = 0
}

/// 日を移したことが分かるように、一覧を横から滑り込ませる
private struct DaySlideEffect: ViewModifier {
    let slide: DaySlide
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let startX: CGFloat = reduceMotion ? 0 : slide.startX
        content.keyframeAnimator(initialValue: CGFloat.zero, trigger: slide) { list, x in
            list.offset(x: x)
        } keyframes: { _ in
            KeyframeTrack(\.self) {
                MoveKeyframe(startX)
                CubicKeyframe(0, duration: 0.25)
            }
        }
    }
}

struct TimelineRow: View {
    let habit: Habit
    let done: Bool
    /// 今日より先の日。予定として見せるだけで、押せない。
    let isFuture: Bool
    let toggle: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Text(habit.timeText)
                .font(.subheadline).monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 48, alignment: .leading)
                .padding(.top, 14)
            Circle()
                .fill(done ? Color.accentColor : Color.clear)
                .overlay(Circle().stroke(done ? Color.accentColor : Color.secondary, lineWidth: 2))
                .frame(width: 12, height: 12)
                .padding(.top, 18)
            Button(action: toggle) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(habit.name).font(.headline)
                        Text(isFuture ? "予定" : done ? "完了" : "未完了").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if !isFuture {
                        Image(systemName: done ? "checkmark.square.fill" : "square")
                            .font(.title2)
                            .foregroundStyle(done ? Color.accentColor : Color.secondary)
                    }
                }
                .padding(12)
                .frame(minHeight: 64)
                .background(.background.secondary, in: RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(.plain)
            .disabled(isFuture)
            .accessibilityAddTraits(done ? .isSelected : [])
        }
    }
}
