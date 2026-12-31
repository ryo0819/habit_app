import Foundation

/// 食事ページの「やること」1 つ
struct MealTaskItem: Identifiable, Equatable, Sendable {
    enum Kind: Sendable {
        case daily, weekly, once
    }

    /// 保存と書き出しファイルに使うので、既定の項目の id は変えない
    let id: String
    let title: String
    /// 「今日」で使う短い名前
    var short: String
    var detail: String = ""
    var kind: Kind = .daily
    /// 週に何回か。毎日と 1 回だけの項目は 0
    var perWeek: Int = 0
    /// 記録から自動で決まる（手では付けられない）
    var isAuto: Bool = false
    var isCustom: Bool = false
}

/// 既定の「やること」。Web 版（src/meal/tasks.ts）と同じ id にそろえる
enum MealTaskList {
    static let builtin: [MealTaskItem] = [
        MealTaskItem(id: "protein", title: "たんぱく質を目標まで食べる", short: "たんぱく質を目標まで",
                     detail: "1食20〜40gずつ、朝・昼・夕に分けます。食事を記録すると自動で付きます。", isAuto: true),
        MealTaskItem(id: "calorie", title: "カロリーを目標の±10%に収める", short: "カロリー±10%",
                     detail: "少なすぎても筋肉が落ちます。食事を記録すると自動で付きます。", isAuto: true),
        MealTaskItem(id: "weigh", title: "朝いちで体重を量る", short: "朝いちで体重",
                     detail: "起きてトイレのあと、食べる前に。「推移」に体重を入れると自動で付きます。", isAuto: true),
        MealTaskItem(id: "vegetables", title: "野菜を毎食1皿とる", short: "野菜を毎食1皿",
                     detail: "1日350gが目安。かさが出て空腹がまぎれます。"),
        MealTaskItem(id: "steps", title: "8,000歩あるく", short: "8,000歩あるく",
                     detail: "厚生労働省の成人向けの目安です。今より1,000歩増やすだけでも前進です。"),
        MealTaskItem(id: "sleep", title: "6時間以上ねる", short: "6時間以上ねる",
                     detail: "できれば7時間。寝不足は食欲と筋トレの質に響きます。"),
        MealTaskItem(id: "training", title: "筋トレ（全身）", short: "筋トレをした",
                     detail: "減量中に筋肉を残す合図です。メニューのAとBを交互に。", kind: .weekly, perWeek: 3),
        MealTaskItem(id: "review", title: "体重の週平均を見て量を調整", short: "週平均を見て調整",
                     detail: "「推移」で判定します。週に体重の0.5〜1%減までが、筋肉を残しやすいペースです。",
                     kind: .weekly, perWeek: 1),
        MealTaskItem(id: "set-target", title: "自分の目標を計算する", short: "目標を計算",
                     detail: "「目標」に身長・体重などを入れます。", kind: .once, isAuto: true),
        MealTaskItem(id: "stock-up", title: "常備する食材を買う", short: "食材を買う",
                     detail: "「食べもの」の買いものの目安を参考に。", kind: .once),
        MealTaskItem(id: "training-place", title: "筋トレの場所を決める", short: "場所を決める",
                     detail: "ジムでも、家にダンベル1組でも始められます。", kind: .once),
        MealTaskItem(id: "photo", title: "いまの体を正面と横から撮る", short: "体を撮る",
                     detail: "体重が動かない時期も、見た目の変化がわかります。", kind: .once),
    ]

    static func isBuiltin(_ id: String) -> Bool { builtin.contains { $0.id == id } }

    /// 筋トレの種目
    struct Exercise: Identifiable, Sendable {
        let name: String
        let note: String
        let sets: String
        var id: String { name }
    }

    struct Menu: Identifiable, Sendable {
        let id: String
        let title: String
        let exercises: [Exercise]
    }

    /// 全身の筋トレ。A と B を交互に行う
    static let training: [Menu] = [
        Menu(id: "A", title: "しゃがむ・押す・引く", exercises: [
            Exercise(name: "スクワット", note: "家：ダンベルを持って／ジム：バーベル", sets: "3×8〜12"),
            Exercise(name: "ベンチプレス", note: "家：腕立て伏せ（ひざ付き可）", sets: "3×8〜12"),
            Exercise(name: "ラットプルダウン", note: "家：ダンベルを片手で引くロー", sets: "3×8〜12"),
            Exercise(name: "サイドレイズ", note: "軽めのダンベルやペットボトル", sets: "2×12〜15"),
            Exercise(name: "プランク", note: "腰を反らさない", sets: "3×30〜45秒"),
        ]),
        Menu(id: "B", title: "股関節・肩・背中", exercises: [
            Exercise(name: "ルーマニアンデッドリフト", note: "家：ダンベル。背中は丸めない", sets: "3×8〜12"),
            Exercise(name: "ショルダープレス", note: "家：座ってダンベル", sets: "3×8〜12"),
            Exercise(name: "シーテッドロー", note: "家：ダンベルを両手で引くロー", sets: "3×8〜12"),
            Exercise(name: "ブルガリアンスクワット", note: "ジム：レッグプレスでも可", sets: "2×8〜12"),
            Exercise(name: "クランチ", note: "みぞおちから丸める", sets: "3×12〜15"),
        ]),
    ]

    /// 次にやるのは A か B か（その日より前に筋トレをした回数で決める）
    static func nextTraining(before dayKey: String, trainedDays: [String]) -> String {
        trainedDays.filter { $0 < dayKey }.count.isMultiple(of: 2) ? "A" : "B"
    }
}
