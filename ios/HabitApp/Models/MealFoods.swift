import Foundation

/// 食品の分類
enum MealFoodCategory: String, CaseIterable, Identifiable, Sendable {
    case protein, home, out, staple, vegetable, fat, snack

    var id: String { rawValue }

    var label: String {
        switch self {
        case .protein: "たんぱく質"
        case .home: "自炊の料理"
        case .out: "外食・コンビニ"
        case .staple: "主食"
        case .vegetable: "野菜・果物"
        case .fat: "脂質"
        case .snack: "間食・酒"
        }
    }
}

/// 食品や料理 1 つ。値は一般的な目安で、市販品は袋の栄養成分表示のほうが正確。
struct MealFood: Equatable, Identifiable, Sendable {
    /// 提案での使い方
    enum Role: String, Sendable {
        /// 主菜の素材
        case main
        /// 主食
        case base
        /// 副菜
        case greens
        /// 1 食になる料理
        case dish
        /// 間食や、足りない分に
        case side
    }

    let name: String
    let serving: String
    let macros: MealMacros
    let category: MealFoodCategory
    /// 含む食材（「避ける食材」で提案から外すのに使う）
    let contains: [String]
    let roles: [Role]

    var id: String { name }
    var draft: MealDraft { MealDraft(name: name, serving: serving, macros: macros) }

    /// 高たんぱくな素材か、PFC の整った料理に付ける印
    var badge: String? {
        let protein = macros.energyShare(of: .protein)
        let fat = macros.energyShare(of: .fat)
        let carb = macros.energyShare(of: .carb)
        if protein >= 0.45 && fat <= 0.3 { return "高たんぱく・低脂質" }
        let isMeal = category == .home || category == .out
        if isMeal && protein >= 0.19 && fat <= 0.28 && (0.3...0.68).contains(carb) { return "PFCが整っている" }
        return nil
    }

    func isAllowed(avoiding avoid: [String]) -> Bool {
        !contains.contains { avoid.contains($0) }
    }
}

/// 食品と料理の表。Web 版（my-dashboard-web の src/meal/foods.ts）と同じ中身にそろえる。直すときは両方を直す。
enum MealFoods {
    static let all: [MealFood] = protein + staple + vegetable + fat + home + out + snack

    /// 避ける食材として選べるもの。name は保存に使うので変えない
    struct Avoidable: Identifiable, Sendable {
        let name: String
        let label: String
        var id: String { name }

        init(_ name: String, label: String? = nil) {
            self.name = name
            self.label = label ?? name
        }
    }

    static let avoidable: [Avoidable] = [
        Avoidable("卵"), Avoidable("乳", label: "乳製品"), Avoidable("小麦"), Avoidable("そば"), Avoidable("えび"),
        Avoidable("魚"), Avoidable("大豆"), Avoidable("鶏", label: "鶏肉"), Avoidable("豚", label: "豚肉"),
        Avoidable("牛", label: "牛肉"), Avoidable("ナッツ"),
    ]

    /// 買いものの目安
    struct StockItem: Identifiable, Sendable {
        let name: String
        let amount: String
        let note: String
        var id: String { name }
    }

    static let stock: [StockItem] = [
        StockItem(name: "冷凍の鶏むね・ささみ", amount: "1kg", note: "焼く・ゆでる・そぼろに。主菜の柱"),
        StockItem(name: "卵", amount: "10個", note: "朝に2個で約12gのたんぱく質"),
        StockItem(name: "納豆・豆腐", amount: "各3個", note: "火を使わず足せる"),
        StockItem(name: "さば缶・ツナ水煮缶", amount: "各2缶", note: "魚の脂質もとれる"),
        StockItem(name: "無脂肪ギリシャヨーグルト", amount: "4個", note: "間食の置き換えに"),
        StockItem(name: "冷凍ブロッコリー・きのこ", amount: "各1袋", note: "野菜1皿がすぐ出せる"),
        StockItem(name: "ごはん（150gずつ冷凍）", amount: "7食分", note: "量がぶれなくなる"),
    ]

    // 名前, 量, P, F, C, 分類, 含む食材, 役割, カロリー（省くと P×4＋F×9＋C×4）

    /// たんぱく質
    private static let protein: [MealFood] = [
        food("鶏むね肉（皮なし）", "生100g", 23.3, 1.9, 0.1, .protein, "鶏", "main"),
        food("鶏ささみ", "生100g", 23.9, 0.8, 0.1, .protein, "鶏", "main"),
        food("鶏もも肉（皮なし）", "生100g", 19, 5, 0, .protein, "鶏", "main"),
        food("サラダチキン", "1個 110g", 25, 1.5, 1, .protein, "鶏", "main side"),
        food("豚ヒレ肉", "生100g", 22.2, 3.7, 0.3, .protein, "豚", "main"),
        food("豚もも肉（脂身なし）", "生100g", 21.5, 6, 0.2, .protein, "豚", "main"),
        food("牛もも肉（赤身）", "生100g", 21.2, 4.3, 0.4, .protein, "牛", "main"),
        food("鮭", "1切れ 80g", 17.8, 3.3, 0.1, .protein, "魚", "main"),
        food("さば", "1切れ 80g", 16.5, 13.4, 0.2, .protein, "魚", "main"),
        food("まぐろ赤身（刺身）", "80g", 21.1, 1.1, 0.1, .protein, "魚", "main side"),
        food("ツナ水煮缶", "1缶 70g", 11.2, 0.5, 0.1, .protein, "魚", "main side"),
        food("さば水煮缶", "半缶 95g", 19.9, 10.2, 0.2, .protein, "魚", "main"),
        food("えび（むき身）", "100g", 19.6, 0.6, 0.7, .protein, "えび", "main"),
        food("卵", "1個", 6.1, 5.1, 0.2, .protein, "卵", "side"),
        food("木綿豆腐", "半丁 150g", 10.5, 7.4, 2.3, .protein, "大豆", "main"),
        food("納豆", "1パック 45g", 7.4, 4.5, 5.4, .protein, "大豆", "side"),
        food("ギリシャヨーグルト（無脂肪・無糖）", "1個 110g", 12, 0, 5, .protein, "乳", "side"),
        food("ホエイプロテイン", "1杯 30g", 22, 1.8, 2.5, .protein, "乳", "side"),
        food("カッテージチーズ", "50g", 6.7, 2.3, 1, .protein, "乳", "side"),
        food("枝豆（ゆで）", "さや除く50g", 5.8, 3.1, 4.5, .protein, "大豆", "side"),
        food("低脂肪牛乳", "200ml", 7.8, 2.1, 11.3, .protein, "乳", "side"),
    ]

    /// 主食
    private static let staple: [MealFood] = [
        food("白ごはん", "茶碗1杯 150g", 3.8, 0.5, 55.7, .staple, "", "base"),
        food("白ごはん（少なめ）", "100g", 2.5, 0.3, 37.1, .staple, "", "base"),
        food("玄米ごはん", "茶碗1杯 150g", 4.2, 1.5, 53.4, .staple, "", "base"),
        food("オートミール", "40g", 5.5, 2.3, 27.6, .staple, "", "base"),
        food("そば（ゆで）", "1玉 200g", 9.6, 2, 52, .staple, "そば 小麦", "base"),
        food("うどん（ゆで）", "1玉 200g", 5.2, 0.8, 43.2, .staple, "小麦", "base"),
        food("食パン", "6枚切り1枚", 5.3, 2.5, 27.8, .staple, "小麦 乳", ""),
        food("さつまいも（蒸し）", "100g", 1.2, 0.2, 31.9, .staple, "", "base side"),
        food("じゃがいも（蒸し）", "100g", 1.9, 0.3, 18.1, .staple, "", "base"),
    ]

    /// 野菜・果物
    private static let vegetable: [MealFood] = [
        food("ブロッコリー（ゆで）", "100g", 3.9, 0.4, 5.2, .vegetable, "", "greens"),
        food("野菜サラダ（ドレッシングなし）", "1皿 120g", 1.5, 0.2, 5.5, .vegetable, "", "greens"),
        food("きのこのソテー（油なし）", "100g", 2.7, 0.5, 4.8, .vegetable, "", "greens"),
        food("みそ汁（豆腐・わかめ）", "1杯", 2.5, 1.2, 4, .vegetable, "大豆", "greens"),
        food("バナナ", "1本", 1.1, 0.2, 22.5, .vegetable, "", "side"),
        food("りんご", "半分 120g", 0.1, 0.2, 18.6, .vegetable, "", "side"),
    ]

    /// 脂質
    private static let fat: [MealFood] = [
        food("アボカド", "半分 70g", 1.5, 12.3, 5.5, .fat, "", ""),
        food("素焼きアーモンド", "10粒 10g", 2, 5.4, 2.1, .fat, "ナッツ", "side"),
        food("オリーブオイル", "小さじ1", 0, 4, 0, .fat, "", ""),
        food("マヨネーズ", "大さじ1", 0.2, 9.1, 0.4, .fat, "卵 大豆", ""),
    ]

    /// 自炊の料理
    private static let home: [MealFood] = [
        food("鶏むねの照り焼き定食", "ごはん150g・みそ汁", 43, 8, 72, .home, "鶏 大豆 小麦", "dish"),
        food("むね肉の親子丼", "ごはん150g", 38, 10, 69, .home, "鶏 卵 大豆 小麦", "dish"),
        food("鮭の塩焼き定食", "ごはん150g・冷奴・みそ汁", 30, 9, 64, .home, "魚 大豆 小麦", "dish"),
        food("豚ヒレのしょうが焼き定食", "ごはん150g・みそ汁", 35, 10, 72, .home, "豚 大豆 小麦", "dish"),
        food("豆腐入りむねハンバーグ定食", "ごはん150g・サラダ", 38, 11, 67, .home, "鶏 卵 大豆 小麦", "dish"),
        food("まぐろ赤身丼", "ごはん180g", 32, 2, 70, .home, "魚 大豆 小麦", "dish"),
        food("鶏むねの梅しそそば", "そば1玉", 30, 4, 58, .home, "鶏 そば 小麦 大豆 魚", "dish"),
        food("鮭と卵のオートミール雑炊", "オーツ40g", 31, 11, 31, .home, "魚 卵 大豆 小麦", "dish"),
        food("麻婆豆腐（赤身ひき肉）＋ごはん", "ごはん150g", 26, 17, 64, .home, "豚 大豆 小麦", "dish"),
        food("納豆卵かけごはん＋みそ汁", "ごはん150g", 20, 11, 65, .home, "大豆 卵 小麦 魚", "dish"),
        food("鶏と野菜のスープ＋おにぎり", "むね100g・おにぎり1個", 28, 2, 49, .home, "鶏", "dish"),
        food("えびとブロッコリーの塩炒め", "おかずのみ", 27, 5, 7, .home, "えび", "dish"),
        food("牛赤身とトマトの煮込み＋ごはん", "もも100g・ごはん150g", 27, 9, 68, .home, "牛", "dish"),
    ]

    /// 外食・コンビニ
    private static let out: [MealFood] = [
        food("牛丼（並）", "1杯", 20, 23, 92, .out, "牛 大豆 小麦", "dish"),
        food("鮭おにぎり", "1個", 4.5, 1.2, 38, .out, "魚 大豆 小麦", "side"),
        food("ざるそば", "1人前", 12, 2, 64, .out, "そば 小麦 大豆 魚", "dish"),
        food("刺身定食", "ごはん200g・みそ汁", 35, 9, 85, .out, "魚 大豆 小麦", "dish"),
        food("にぎり寿司", "8貫", 24, 6, 70, .out, "魚 えび 卵 大豆 小麦", "dish"),
        food("さばの塩焼き定食", "ごはん200g・みそ汁", 29, 21, 85, .out, "魚 大豆 小麦", "dish"),
        food("カレーライス", "1皿", 16, 22, 108, .out, "豚 牛 小麦 乳 大豆", "dish"),
        food("しょうゆラーメン", "1杯", 22, 14, 72, .out, "小麦 豚 鶏 大豆 卵", "dish"),
        food("カツ丼", "1杯", 32, 30, 110, .out, "豚 卵 小麦 大豆", "dish"),
        food("とんかつ定食", "ごはん200g", 35, 38, 95, .out, "豚 卵 小麦 大豆", "dish"),
        food("から揚げ", "5個 150g", 28, 25, 14, .out, "鶏 小麦 大豆 卵", "dish"),
        food("ミートソースパスタ", "1皿", 24, 18, 92, .out, "小麦 牛 豚 乳", "dish"),
        food("ハンバーガー", "1個", 13, 10, 31, .out, "牛 小麦 乳 卵", "dish"),
    ]

    /// 間食・酒
    private static let snack: [MealFood] = [
        food("プロテインバー", "1本", 15, 8, 15, .snack, "乳 大豆 小麦 ナッツ", "side"),
        food("ショートケーキ", "1個 100g", 7, 15, 42, .snack, "卵 乳 小麦", ""),
        food("ポテトチップス", "1袋 60g", 2.8, 21, 33, .snack, "", ""),
        food("ビール", "350ml", 1, 0, 11, .snack, "", "", kcal: 137),
    ]

    private static func food(_ name: String, _ serving: String, _ protein: Double, _ fat: Double, _ carb: Double,
                             _ category: MealFoodCategory, _ contains: String, _ roles: String,
                             kcal: Double? = nil) -> MealFood {
        MealFood(
            name: name,
            serving: serving,
            macros: MealMacros(protein: protein, fat: fat, carb: carb,
                               kcal: kcal ?? MealMacros.kcal(protein: protein, fat: fat, carb: carb)),
            category: category,
            contains: contains.split(separator: " ").map(String.init),
            roles: roles.split(separator: " ").compactMap { MealFood.Role(rawValue: String($0)) }
        )
    }

    /// 言い換え。左の言葉を含む食品は、右の言葉でも見つかる
    private static let aliases: [(word: String, others: String)] = [
        ("ごはん", "白米 ご飯 米 ライス"), ("鮭", "さけ しゃけ サーモン"), ("卵", "たまご 玉子"),
        ("鶏", "とり チキン"), ("豚", "ぶた ポーク"), ("牛", "ぎゅう ビーフ"), ("まぐろ", "鮪"),
        ("さば", "鯖"), ("豆腐", "とうふ"), ("納豆", "なっとう"), ("枝豆", "えだまめ"),
    ]

    /// 名前が検索語に当てはまるか。空白で区切った言葉はすべて含むこと
    static func matches(_ name: String, query: String) -> Bool {
        let terms = normalize(query).split(whereSeparator: \.isWhitespace)
        guard !terms.isEmpty else { return true }
        let extra = aliases.filter { name.contains($0.word) }.map { $0.others }
        let haystack = normalize(([name] + extra).joined(separator: " "))
        return terms.allSatisfy { haystack.contains($0) }
    }

    /// ひらがなとカタカナ、大文字と小文字、全角と半角を区別しない形にする
    private static func normalize(_ text: String) -> String {
        let folded = text.folding(options: [.caseInsensitive, .widthInsensitive], locale: nil)
        return folded.applyingTransform(.hiraganaToKatakana, reverse: true) ?? folded
    }
}
