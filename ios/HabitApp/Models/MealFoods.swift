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
        case .fat: "脂質・調味料"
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

/// 食品の一覧と検索、避ける食材、買いものの目安。表の中身は MealFoodTable にある。
enum MealFoods {
    static let all: [MealFood] = MealFoodTable.groups.flatMap { $0 }

    /// 名前から食品を引く表
    static let byName: [String: MealFood] = Dictionary(all.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })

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

    /// 言い換え。左の言葉を含む食品は、右の言葉でも見つかる
    private static let aliases: [(word: String, others: String)] = [
        ("ごはん", "白米 ご飯 米 ライス"), ("鮭", "さけ しゃけ サーモン"), ("卵", "たまご 玉子"), ("鶏", "とり チキン"), ("豚", "ぶた ポーク"),
        ("牛", "ぎゅう ビーフ"), ("まぐろ", "鮪"), ("さば", "鯖"), ("豆腐", "とうふ"), ("納豆", "なっとう"), ("枝豆", "えだまめ"),
        ("えび", "海老 エビ"), ("ぶり", "鰤"), ("あじ", "鯵"), ("いわし", "鰯"), ("うどん", "饂飩"), ("そば", "蕎麦"),
        ("しょうが", "生姜"), ("みそ", "味噌"), ("なす", "茄子"), ("かぼちゃ", "南瓜"), ("さつまいも", "さつま芋"),
        ("じゃがいも", "じゃが芋 馬鈴薯"), ("から揚げ", "唐揚げ 唐揚 からあげ"), ("ギョーザ", "餃子"), ("餃子", "ぎょうざ"), ("牛乳", "ミルク"),
        ("青椒肉絲", "チンジャオロース"), ("回鍋肉", "ホイコーロー"), ("棒棒鶏", "バンバンジー"), ("八宝菜", "はっぽうさい"), ("酢豚", "すぶた"),
        ("雑炊", "ぞうすい"), ("弁当", "べんとう"), ("かつお", "鰹"), ("さんま", "秋刀魚"), ("うなぎ", "鰻"), ("かに", "蟹"),
        ("かき（貝）", "牡蠣"), ("鯛", "たい"), ("たい（", "鯛"), ("たいの", "鯛"), ("いか", "烏賊"), ("たこ", "蛸"),
        ("大根", "だいこん"), ("にんじん", "人参"), ("玉ねぎ", "たまねぎ 玉葱"), ("ねぎ", "葱"), ("白菜", "はくさい"), ("里いも", "里芋"),
        ("れんこん", "蓮根"), ("ごぼう", "牛蒡"), ("長いも", "山芋 やまいも"), ("きのこ", "茸"), ("豆乳", "とうにゅう"), ("厚揚げ", "あつあげ"),
        ("焼き鳥", "やきとり"), ("焼肉", "焼き肉 やきにく"), ("寿司", "すし 鮨"), ("のにぎり", "寿司 すし"), ("軍艦", "寿司 すし"),
        ("丼", "どんぶり"), ("鍋", "なべ"), ("定食", "ていしょく"), ("春巻き", "はるまき"), ("焼売", "シュウマイ"), ("油淋鶏", "ユーリンチー"),
        ("小籠包", "ショーロンポー"), ("天津飯", "てんしんはん"), ("麻婆", "マーボー"), ("参鶏湯", "サムゲタン"), ("酸辣湯麺", "サンラータンメン"),
        ("照り焼き", "てりやき"), ("塩焼き", "しおやき"), ("煮付け", "につけ"), ("たらの", "鱈"), ("たらと", "鱈"),
    ]

    /// 食品ごとの、検索に使う文字列。1 文字打つたびに全件を作り直さないよう、先に作っておく
    private static let searchTexts: [String: String] = byName.mapValues { makeSearchText($0.name) }

    private static func makeSearchText(_ name: String) -> String {
        let extra = aliases.filter { name.contains($0.word) }.map { $0.others }
        return normalize(([name] + extra).joined(separator: " "))
    }

    /// 検索語から、名前が当てはまるかを調べる関数を作る。空白で区切った言葉はすべて含むこと
    static func matcher(for query: String) -> (String) -> Bool {
        let terms = normalize(query).split(whereSeparator: \.isWhitespace).map(String.init)
        return { name in
            guard !terms.isEmpty else { return true }
            let text = searchTexts[name] ?? makeSearchText(name)
            return terms.allSatisfy { text.contains($0) }
        }
    }

    /// ひらがなとカタカナ、大文字と小文字、全角と半角を区別しない形にする
    private static func normalize(_ text: String) -> String {
        let folded = text.folding(options: [.caseInsensitive, .widthInsensitive], locale: nil)
        return folded.applyingTransform(.hiraganaToKatakana, reverse: true) ?? folded
    }
}
