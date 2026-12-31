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
    /// 料理と、素材の組み合わせを、それぞれ何件まで出すか
    private static let maxPerKind = 9
    /// 日ごとに顔ぶれを変えるために足すずれの大きさ
    private static let dailyShuffle = 0.2
    /// 同じ主食や副菜ばかりにならないように、使うたびに足すずれ
    private static let repeatPenalty = 0.08
    /// 鶏肉ばかり、牛肉ばかりにならないように、同じ種類を選ぶたびに足すずれ
    private static let familyPenalty = 0.12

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

    /// 次に食べるものの候補。残りに合う順で、料理と組み合わせを交互に並べる。
    /// seed（ふつうは DayKey）が変わると、同じくらい合うものの中で顔ぶれが入れ替わる。
    static func list(for room: MealRoom, avoiding avoid: [String], seed: String,
                     foods: [MealFood] = MealFoods.all) -> [MealSuggestion] {
        guard room.remaining.kcal >= minimumKcal else { return [] }
        let usable = foods.filter { $0.isAllowed(avoiding: avoid) }
        let limit = room.remaining.kcal * 1.08

        if room.share.kcal < lightKcal {
            let singles = usable.filter { $0.roles.contains(.side) || $0.roles.contains(.main) }
            return pickSingles(singles, count: maxPerKind * 2, room: room, limit: limit, seed: seed)
        }

        let dishes = pickSingles(usable.filter { $0.roles.contains(.dish) }, count: maxPerKind,
                                 room: room, limit: limit, seed: seed)
        let combos = pickCombos(usable, room: room, limit: limit, seed: seed)
        var result: [MealSuggestion] = []
        for index in 0..<max(dishes.count, combos.count) {
            if index < dishes.count { result.append(dishes[index]) }
            if index < combos.count { result.append(combos[index]) }
        }
        return result
    }

    /// 名前と日から決まる 0〜1 の値。同じ日なら、開き直しても並びが変わらない。
    /// Hasher は起動のたびに値が変わるので使わない。
    static func dailyRandom(_ name: String, seed: String) -> Double {
        var hash: UInt32 = 0
        for scalar in "\(seed)|\(name)".unicodeScalars { hash = hash &* 31 &+ scalar.value }
        // 似た名前が似た値にならないように混ぜる
        hash = (hash ^ (hash >> 15)) &* 0x2C1B_3C6D
        return Double(hash ^ (hash >> 12)) / 4_294_967_296
    }

    private struct Candidate {
        let food: MealFood
        let score: Double
        /// 同じ種類かを見る名前（「含む食材」の先頭）
        var family: String { food.contains.first ?? food.name }
    }

    /// ずれの小さい順に count 件選ぶ。同じ種類が続くほど後ろに回す
    private static func pickVaried(_ candidates: [Candidate], count: Int) -> [MealFood] {
        var left = candidates
        var used: [String: Int] = [:]
        var picked: [MealFood] = []
        while picked.count < count && !left.isEmpty {
            var bestIndex = 0
            var bestScore = Double.infinity
            for (index, candidate) in left.enumerated() {
                let total = candidate.score + Double(used[candidate.family] ?? 0) * familyPenalty
                if total < bestScore {
                    bestIndex = index
                    bestScore = total
                }
            }
            let best = left.remove(at: bestIndex)
            used[best.family, default: 0] += 1
            picked.append(best.food)
        }
        return picked
    }

    private static func pickSingles(_ foods: [MealFood], count: Int, room: MealRoom, limit: Double,
                                    seed: String) -> [MealSuggestion] {
        let candidates = foods.filter { $0.macros.kcal <= limit }.map { food in
            Candidate(food: food, score: mismatch(food.macros, share: room.share, target: room.target)
                + dailyRandom(food.name, seed: seed) * dailyShuffle)
        }
        return pickVaried(candidates, count: count).map { MealSuggestion(food: $0) }
    }

    /// 主食と副菜の組み合わせ
    private struct SidePair {
        let base: MealFood
        let greens: MealFood
        let macros: MealMacros
    }

    /// 主菜の素材 × 主食 × 副菜。主菜ごとに、残りにいちばん合う組み合わせを 1 つ選ぶ。
    /// 生の肉は 100g と 150g の 2 通りを試す。
    private static func pickCombos(_ foods: [MealFood], room: MealRoom, limit: Double,
                                   seed: String) -> [MealSuggestion] {
        let greens = foods.filter { $0.roles.contains(.greens) }
        let sides = foods.filter { $0.roles.contains(.base) }.flatMap { base in
            greens.map { SidePair(base: base, greens: $0, macros: base.macros + $0.macros) }
        }

        func bestFor(_ main: MealFood, used: [String: Int]) -> (quantity: Double, side: SidePair, score: Double)? {
            var best: (quantity: Double, side: SidePair, score: Double)?
            let quantities: [Double] = main.serving == "生100g" ? [1, 1.5] : [1]
            for quantity in quantities {
                let mainMacros = main.macros * quantity
                for side in sides {
                    let macros = mainMacros + side.macros
                    guard macros.kcal <= limit else { continue }
                    let repeats = (used[side.base.name] ?? 0) + (used[side.greens.name] ?? 0)
                    let score = mismatch(macros, share: room.share, target: room.target)
                        + Double(repeats) * repeatPenalty
                    if let current = best, score >= current.score { continue }
                    best = (quantity, side, score)
                }
            }
            return best
        }

        let candidates = foods.filter { $0.roles.contains(.main) }.compactMap { food -> Candidate? in
            guard let best = bestFor(food, used: [:]) else { return nil }
            return Candidate(food: food, score: best.score + dailyRandom(food.name, seed: seed) * dailyShuffle)
        }
        var used: [String: Int] = [:]
        var result: [MealSuggestion] = []
        for main in pickVaried(candidates, count: maxPerKind) {
            guard let best = bestFor(main, used: used) else { continue }
            used[best.side.base.name, default: 0] += 1
            used[best.side.greens.name, default: 0] += 1
            result.append(MealSuggestion(main: MealSuggestion.Part(food: main, quantity: best.quantity),
                                         others: [best.side.base, best.side.greens]))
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
