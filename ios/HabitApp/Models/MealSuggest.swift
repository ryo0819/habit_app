import Foundation

/// 目標までの残りと、次の 1 食に割り当てる量
struct MealRoom: Equatable, Sendable {
    let target: MealMacros
    /// 目標までの残り。超えていれば負
    let remaining: MealMacros
    /// これから食べる、朝・昼・夕の回数
    let mealsLeft: Int
    /// 次の 1 食に割り当てる量
    let share: MealMacros
    /// 残りが多いので、1 食の上限まで減らしたか
    let isCapped: Bool

    /// 1 食でとる量の上限（1 日の目標に対する割合）
    private static let mealCap = MealMacros(protein: 0.45, fat: 0.42, carb: 0.42, kcal: 0.42)
    /// 朝・昼・夕を「まだ食べられる」とみなす時刻の終わり
    private static let mealEnds: [(meal: MealKind, end: Int)] = [(.breakfast, 10), (.lunch, 15), (.dinner, 24)]

    /// 過ぎた日なら hour に nil を渡す
    init(eaten: [MealEaten], target: MealMacros, hour: Int?) {
        let sum = eaten.map(\.total).total()
        let mealsLeft = Self.mealEnds.filter { slot in
            (hour ?? 0) < slot.end && !eaten.contains { $0.meal == slot.meal }
        }.count
        let divisor = Double(max(1, mealsLeft))
        var remaining = MealMacros.zero
        var share = MealMacros.zero
        for nutrient in MealNutrient.allCases {
            remaining[nutrient] = target[nutrient] - sum[nutrient]
            share[nutrient] = min(remaining[nutrient] / divisor, target[nutrient] * Self.mealCap[nutrient])
        }
        self.target = target
        self.remaining = remaining
        self.mealsLeft = mealsLeft
        self.share = share
        self.isCapped = share.kcal < remaining.kcal / divisor - 1
    }
}

/// 提案する 1 食ぶん。料理 1 つか、素材の組み合わせ
struct MealSuggestion: Identifiable, Sendable {
    struct Part: Sendable {
        let food: MealFood
        let quantity: Double

        /// 「生100g」の 1.5 倍は「生150g」と見せる
        var servingLabel: String {
            quantity == 1.5 ? food.serving.replacingOccurrences(of: "100g", with: "150g") : food.serving
        }
    }

    /// 主になる食品の名前。同じものを続けて出さないために使う
    let key: String
    let parts: [Part]
    let macros: MealMacros

    var id: String { title }
    var title: String { parts.map(\.food.name).joined(separator: "＋") }

    var drafts: [MealDraft] {
        parts.map { part in
            var draft = part.food.draft
            draft.quantity = part.quantity
            return draft
        }
    }

    init(food: MealFood) {
        key = food.name
        parts = [Part(food: food, quantity: 1)]
        macros = food.macros
    }

    init(main: Part, others: [MealFood]) {
        key = main.food.name
        parts = [main] + others.map { Part(food: $0, quantity: 1) }
        macros = parts.map { $0.food.macros * $0.quantity }.total()
    }
}

/// 残りの PFC に合う食事の提案。Web 版（src/meal/suggest.ts）と同じ決め方
enum MealSuggest {
    /// これより残りが少なければ、もう提案しない
    private static let minimumKcal: Double = 80
    /// 1 食ぶんがこれより少なければ、料理ではなく単品をすすめる
    static let lightKcal: Double = 330
    private static let maxCount = 12

    /// 割り当てからのずれ。小さいほど合っている。たんぱく質は不足を、脂質とカロリーは超過を重く見る
    static func mismatch(_ item: MealMacros, share: MealMacros, target: MealMacros) -> Double {
        var total = 0.0
        for nutrient in MealNutrient.allCases where target[nutrient] > 0 {
            let weight: (short: Double, over: Double) = switch nutrient {
            case .protein: (1.8, 0.7)
            case .fat: (0.5, 2.4)
            case .carb: (0.6, 1.3)
            case .kcal: (0.8, 2.4)
            }
            let diff = (item[nutrient] - max(0, share[nutrient])) / target[nutrient]
            total += diff < 0 ? -diff * weight.short : diff * weight.over
        }
        // カロリーに占める脂質が多いものは後ろに回す
        return total + max(0, item.fat * 9 / max(1, item.kcal) - 0.27) * 3
    }

    /// 次に食べるものの候補。残りに合う順で、料理と組み合わせを交互に並べる
    static func list(for room: MealRoom, avoiding avoid: [String],
                     foods: [MealFood] = MealFoods.all) -> [MealSuggestion] {
        guard room.remaining.kcal >= minimumKcal else { return [] }
        let usable = foods.filter { $0.isAllowed(avoiding: avoid) }
        let pool: [MealSuggestion]
        if room.share.kcal < lightKcal {
            pool = usable
                .filter { $0.roles.contains(.side) || $0.roles.contains(.main) }
                .map { MealSuggestion(food: $0) }
        } else {
            pool = usable.filter { $0.roles.contains(.dish) }.map { MealSuggestion(food: $0) } + combos(usable)
        }

        let limit = room.remaining.kcal * 1.08
        let ranked = pool
            .filter { $0.macros.kcal <= limit }
            .map { (item: $0, score: mismatch($0.macros, share: room.share, target: room.target)) }
            .sorted { $0.score < $1.score }
        var seen = Set<String>()
        var best: [MealSuggestion] = []
        for candidate in ranked where seen.insert(candidate.item.key).inserted {
            best.append(candidate.item)
            if best.count == maxCount { break }
        }

        let singles = best.filter { $0.parts.count == 1 }
        let mixes = best.filter { $0.parts.count > 1 }
        var result: [MealSuggestion] = []
        for index in 0..<max(singles.count, mixes.count) {
            if index < singles.count { result.append(singles[index]) }
            if index < mixes.count { result.append(mixes[index]) }
        }
        return result
    }

    /// 主菜の素材 × 主食 × 副菜。生の肉は 100g と 150g の 2 通り
    private static func combos(_ foods: [MealFood]) -> [MealSuggestion] {
        let bases = foods.filter { $0.roles.contains(.base) }
        let greens = foods.filter { $0.roles.contains(.greens) }
        var result: [MealSuggestion] = []
        for main in foods where main.roles.contains(.main) {
            let quantities: [Double] = main.serving == "生100g" ? [1, 1.5] : [1]
            for quantity in quantities {
                let part = MealSuggestion.Part(food: main, quantity: quantity)
                for base in bases {
                    for green in greens {
                        result.append(MealSuggestion(main: part, others: [base, green]))
                    }
                }
            }
        }
        return result
    }

    /// 食品 1 つを選ぶときの「残りに合う順」。1 食ぶんの割り当てをさらに小さく見る
    static func sortedByFit(_ foods: [MealFood], room: MealRoom) -> [MealFood] {
        let t = room.target
        let small = MealMacros(protein: min(room.share.protein, t.protein * 0.4),
                               fat: min(room.share.fat, t.fat * 0.35),
                               carb: min(room.share.carb, t.carb * 0.35),
                               kcal: min(room.share.kcal, t.kcal * 0.36))
        return foods
            .map { (food: $0, score: mismatch($0.macros, share: small, target: t)) }
            .sorted { $0.score < $1.score }
            .map { $0.food }
    }

    /// 追加するときに最初に選んでおく食事。過ぎた日（hour が nil）は、まだ記録のない食事
    static func defaultMeal(eaten: [MealEaten], hour: Int?, kcal: Double = 0) -> MealKind {
        guard let hour else {
            return [MealKind.breakfast, .lunch, .dinner].first { meal in
                !eaten.contains { $0.meal == meal }
            } ?? .snack
        }
        switch hour {
        case ..<10: return .breakfast
        case ..<15: return .lunch
        case 17..<23: return .dinner
        // 1 食ぶんの量なら、間食の時間でも夕食として記録する
        default: return kcal >= lightKcal ? .dinner : .snack
        }
    }
}
