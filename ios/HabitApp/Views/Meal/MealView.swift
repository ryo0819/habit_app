import SwiftData
import SwiftUI

/// 食事ページの中の切り替え
enum MealTab: String, CaseIterable, Identifiable {
    case today, tasks, foods, trend, target

    var id: String { rawValue }

    var title: String {
        switch self {
        case .today: "今日"
        case .tasks: "やること"
        case .foods: "食べもの"
        case .trend: "推移"
        case .target: "目標"
        }
    }
}

/// 食事ページの画面で使う、いまの記録のまとまり
struct MealSnapshot {
    let profile: MealProfileValues?
    let entries: [MealEntry]
    let bodyRecords: [MealBodyRecord]
    let checks: [MealTaskCheck]
    let tasks: [MealTask]
    let dayTargets: [MealDayTarget]
    let now: Date

    var todayKey: String { DayKey.make(now) }

    func entries(on dayKey: String) -> [MealEntry] { entries.filter { $0.dayKey == dayKey } }

    /// その日の目標。過去の日は、記録したときの控えがあればそれを使う
    func target(on dayKey: String) -> MealMacros {
        if dayKey < todayKey, let kept = dayTargets.first(where: { $0.dayKey == dayKey }) { return kept.target }
        return MealTargetPlan(profile ?? .placeholder).target
    }

    /// 今日なら今の時（0〜23）、過ぎた日なら nil
    func hour(on dayKey: String) -> Int? {
        dayKey < todayKey ? nil : Calendar.current.component(.hour, from: now)
    }

    /// DayKey から体重を引く表
    var weights: [String: Double] {
        var result: [String: Double] = [:]
        for record in bodyRecords { result[record.dayKey] = record.weightKg }
        return result
    }

    // MARK: やること

    /// 外したものを除いた一覧。既定の項目のあとに、自分で足した項目
    var visibleTasks: [MealTaskItem] {
        let hidden = Set(tasks.filter(\.isHidden).map(\.id))
        let custom = tasks.filter { !$0.isHidden && !MealTaskList.isBuiltin($0.id) }.map { task in
            MealTaskItem(id: task.id, title: task.title, short: task.title,
                         kind: task.perWeek > 0 ? .weekly : .daily, perWeek: task.perWeek, isCustom: true)
        }
        return MealTaskList.builtin.filter { !hidden.contains($0.id) } + custom
    }

    func isDone(_ item: MealTaskItem, on dayKey: String) -> Bool {
        switch item.id {
        case "protein", "calorie":
            let eaten = entries(on: dayKey)
            guard !eaten.isEmpty else { return false }
            let sum = eaten.map(\.total).total()
            let target = self.target(on: dayKey)
            return item.id == "protein"
                ? sum.protein >= target.protein * 0.95
                : MealAdvice.judge(.kcal, sum: sum, target: target) == .ok
        case "weigh":
            return bodyRecords.contains { $0.dayKey == dayKey && $0.weightKg != nil }
        case "set-target":
            return profile != nil
        default:
            return checks.contains { $0.taskID == item.id && (item.kind == .once || $0.dayKey == dayKey) }
        }
    }

    /// その日を含む週（日曜はじまり）に付けた回数
    func weekCount(_ item: MealTaskItem, on dayKey: String) -> Int {
        guard let date = DayKey.date(from: dayKey) else { return 0 }
        let week = Set(DayKey.week(containing: date).map { DayKey.make($0) })
        return checks.filter { $0.taskID == item.id && week.contains($0.dayKey) }.count
    }
}

/// 直している 1 品。編集の画面を開いたまま消してもモデルに触れないよう、値を写して渡す
struct MealEditing: Identifiable {
    let id: String
    let meal: MealKind
    let draft: MealDraft

    init(_ entry: MealEntry) {
        id = entry.id
        meal = entry.meal
        draft = entry.draft
    }
}

/// 食事ページ。食べたものを記録して、PFC の過不足と、次に食べるものの案を見る。
struct MealView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Query(sort: \MealEntry.createdAt) private var entries: [MealEntry]
    @Query(sort: \MealProfile.updatedAt, order: .reverse) private var profiles: [MealProfile]
    @Query(sort: \MealBodyRecord.dayKey) private var bodyRecords: [MealBodyRecord]
    @Query private var checks: [MealTaskCheck]
    @Query(sort: \MealTask.updatedAt) private var tasks: [MealTask]
    @Query private var dayTargets: [MealDayTarget]

    @State private var tab = MealTab.today
    @State private var now = Date.now
    /// 見ている日。nil なら今日（日付が変わったら追いかける）
    @State private var pickedDay: String?
    @State private var addingMeal: MealKind?
    @State private var editing: MealEditing?
    @State private var notice: MealNotice?

    private var store: MealStore { MealStore(context: context) }

    private var snapshot: MealSnapshot {
        MealSnapshot(profile: profiles.first?.values, entries: entries, bodyRecords: bodyRecords,
                     checks: checks, tasks: tasks, dayTargets: dayTargets, now: now)
    }

    var body: some View {
        let data = snapshot
        let dayKey = pickedDay ?? data.todayKey
        NavigationStack {
            VStack(spacing: 0) {
                Picker("表示", selection: $tab) {
                    ForEach(MealTab.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                content(data, dayKey: dayKey)
            }
            .background(CountdownPalette.background)
            .navigationTitle("食事")
            .navigationBarTitleDisplayMode(.inline)
            .menuToolbar()
            .overlay(alignment: .bottom) { noticeBar }
            .sheet(item: $addingMeal) { meal in
                MealAddSheet(initialMeal: meal, entries: entries) { drafts, meal in
                    add(drafts, meal: meal, dayKey: dayKey)
                }
            }
            .sheet(item: $editing) { item in
                MealEditSheet(item: item) { draft, meal in
                    store.update(entryID: item.id, draft: draft, meal: meal)
                } delete: {
                    delete(entryID: item.id)
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)
                .receive(on: DispatchQueue.main)) { _ in now = .now }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { now = .now }
            }
        }
    }

    @ViewBuilder
    private func content(_ data: MealSnapshot, dayKey: String) -> some View {
        switch tab {
        case .today:
            MealTodayView(data: data, dayKey: dayKey, selectDay: selectDay,
                          add: { add($0, meal: $1, dayKey: dayKey) },
                          openAdd: { now = .now; addingMeal = $0 },
                          edit: { editing = MealEditing($0) },
                          toggle: { toggle($0, on: dayKey) },
                          openTarget: { tab = .target })
        case .tasks:
            MealTasksView(data: data, dayKey: dayKey, toggle: { toggle($0, on: dayKey) })
        case .foods:
            MealFoodsView(data: data, dayKey: dayKey) { add($0, meal: $1, dayKey: dayKey) }
        case .trend:
            MealTrendView(data: data, dayKey: dayKey, notify: { notice = $0 }, openDay: { key in
                selectDay(key)
                tab = .today
            })
        case .target:
            MealTargetView(data: data, notify: { notice = $0 }, finish: { tab = .today })
        }
    }

    @ViewBuilder
    private var noticeBar: some View {
        if let notice {
            MealNoticeBar(notice: notice) { self.notice = nil }
                .task(id: notice.id) {
                    try? await Task.sleep(for: .seconds(8))
                    guard !Task.isCancelled else { return }
                    self.notice = nil
                }
        }
    }

    private func selectDay(_ key: String) {
        now = .now
        pickedDay = key >= DayKey.make(now) ? nil : key
    }

    private func add(_ drafts: [MealDraft], meal: MealKind, dayKey: String) {
        guard !drafts.isEmpty else { return }
        let ids = store.add(drafts, meal: meal, dayKey: dayKey, todayKey: DayKey.make(.now)).map(\.id)
        let what = drafts.count == 1 ? drafts[0].name : "\(drafts.count)品"
        let protein = drafts.reduce(0) { $0 + $1.macros.protein * $1.quantity }
        notice = MealNotice(text: "\(meal.label)に\(what)を記録しました（P\(MealNumber.whole(protein))g）") {
            store.delete(entryIDs: ids)
        }
    }

    private func delete(entryID: String) {
        guard let entry = entries.first(where: { $0.id == entryID }) else { return }
        // 消したあとはモデルに触れないので、戻すのに要る値を先に写す
        let item = MealEditing(entry)
        let dayKey = entry.dayKey
        let createdAt = entry.createdAt
        store.delete(entryIDs: [entryID])
        notice = MealNotice(text: "「\(item.draft.name)」を削除しました") {
            context.insert(MealEntry(id: item.id, dayKey: dayKey, meal: item.meal, draft: item.draft,
                                     createdAt: createdAt))
            try? context.save()
        }
    }

    private func toggle(_ item: MealTaskItem, on dayKey: String) {
        switch item.id {
        case "weigh": tab = .trend
        case "set-target": tab = .target
        case _ where item.isAuto: notice = MealNotice(text: "食事を記録すると自動で付きます")
        default: store.toggleCheck(item, on: dayKey)
        }
    }
}
