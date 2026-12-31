import Foundation

/// 1 日の目標と、その計算の中身。Web 版（src/meal/nutrition.ts）と同じ式。直すときは両方を直す。
/// - 基礎代謝は国立健康・栄養研究所の式（Ganpule ら 2007）。活動量を掛けて消費カロリーにする
/// - たんぱく質は体重 1kg あたりで決める。BMI 25 を超える分の体重は数えない
/// - 脂質はカロリーの 25%、残りを炭水化物にする
/// - 減らすときも、基礎代謝と 男性 1500 / 女性 1200 kcal の大きいほうを下回らない
struct MealTargetPlan: Equatable, Sendable {
    let target: MealMacros
    /// 基礎代謝
    let bmr: Double
    /// 1 日の消費カロリーの目安
    let tdee: Double
    /// 18 歳未満なので減らす計算をしていない
    let isMinor: Bool
    /// BMI 18.5 未満なので減らす計算をしていない
    let isThin: Bool
    /// 減らしすぎを防ぐ下限の量にしている
    let isFloor: Bool

    init(_ p: MealProfileValues) {
        let sexTerm = p.sex == .female ? 0.9708 : 0.4235
        let megajoules = 0.0481 * p.weightKg + 0.0234 * p.heightCm - 0.0138 * p.age - sexTerm
        let bmr = megajoules * 1000 / 4.186
        let tdee = bmr * p.activity
        let heightM2 = (p.heightCm / 100) * (p.heightCm / 100)
        let isMinor = p.age < 18
        let isThin = p.weightKg / heightM2 < 18.5

        let isBlocked = (isMinor || isThin) && p.goalRate < 0
        let rate = isBlocked ? 0 : p.goalRate
        let adjust = isBlocked ? 0 : p.adjustKcal
        let wanted = tdee * (1 + rate) + adjust
        // もともとの消費カロリーが下限より少ない人には、下限ではなく消費カロリーを使う
        let floor = min(max(bmr, p.sex == .female ? 1200 : 1500), tdee)
        let isCut = rate < 0 || adjust < 0
        let kcal = ((isCut ? max(wanted, floor) : wanted) / 10).rounded() * 10

        let protein = (min(p.weightKg, 25 * heightM2) * p.proteinPerKg).rounded()
        let fat = (kcal * 0.25 / 9).rounded()
        let carb = max(0, ((kcal - protein * 4 - fat * 9) / 4).rounded())

        self.target = MealMacros(protein: protein, fat: fat, carb: carb, kcal: kcal)
        self.bmr = bmr
        self.tdee = tdee
        self.isMinor = isMinor
        self.isThin = isThin
        self.isFloor = isCut && wanted < floor
    }

    /// 週に減る体重の見込み（kg）。増えるなら負
    var weeklyLossKg: Double { (tdee - target.kcal) * 7 / 7200 }
}

enum MealVerdict: Sendable {
    case short, ok, over
}

/// 過不足の判定と文章
enum MealAdvice {
    static func judge(_ nutrient: MealNutrient, value: Double, target: Double) -> MealVerdict {
        guard target > 0 else { return .ok }
        let range: (low: Double, high: Double) = switch nutrient {
        case .protein: (0.9, 1.35)
        case .fat: (0.6, 1.1)
        case .carb: (0.75, 1.12)
        case .kcal: (0.9, 1.1)
        }
        let ratio = value / target
        if ratio < range.low { return .short }
        return ratio > range.high ? .over : .ok
    }

    static func judge(_ nutrient: MealNutrient, sum: MealMacros, target: MealMacros) -> MealVerdict {
        judge(nutrient, value: sum[nutrient], target: target[nutrient])
    }

    /// 脂質が目標のこの割合に来たら、超える前に控えめにするよう伝える
    private static let fatWarning = 0.8

    static func text(sum: MealMacros, target: MealMacros, isPast: Bool, hasEntries: Bool) -> String {
        guard hasEntries else {
            return isPast ? "この日の記録はありません。" : "食べたものを記録すると、お弁当箱が埋まっていきます。"
        }
        return isPast ? pastText(sum: sum, target: target) : todayText(sum: sum, target: target)
    }

    private static func pastText(sum: MealMacros, target: MealMacros) -> String {
        func list(_ verdict: MealVerdict) -> String {
            MealNutrient.pfc
                .filter { judge($0, sum: sum, target: target) == verdict }
                .map { "\($0.label)\(MealNumber.whole(abs(target[$0] - sum[$0])))g" }
                .joined(separator: "、")
        }
        let short = list(.short)
        let over = list(.over)
        if short.isEmpty && over.isEmpty { return "PFCはどれも目標どおりでした。" }
        return (short.isEmpty ? "" : "不足は\(short)。") + (over.isEmpty ? "" : "超過は\(over)。")
    }

    private static func todayText(sum: MealMacros, target: MealMacros) -> String {
        var text = judge(.protein, sum: sum, target: target) == .short
            ? "たんぱく質はあと\(MealNumber.whole(target.protein - sum.protein))g必要です。"
            : "たんぱく質は目標に届きました。"
        let fatLeft = target.fat - sum.fat
        if fatLeft < 0 {
            text += "脂質は\(MealNumber.whole(-fatLeft))g超えたので、次は少ないものを選びましょう。"
        } else if sum.fat >= target.fat * fatWarning {
            text += "脂質はあと\(MealNumber.whole(fatLeft))gなので、次は控えめに。"
        }
        if judge(.carb, sum: sum, target: target) == .over {
            text += "炭水化物は\(MealNumber.whole(sum.carb - target.carb))g超えています。"
        }
        return text
    }
}

/// 体重の週平均の比べ方と、食べる量の調整
struct MealWeightTrend: Equatable, Sendable {
    /// 判定に要る、7 日あたりの体重の記録の数
    static let minimumCount = 3

    let recentCount: Int
    let previousCount: Int
    /// 直近 7 日と、その前の 7 日の平均。どちらかの記録が足りなければ nil
    let recent: Double?
    let previous: Double?

    /// weights は DayKey から体重を引く表
    init(weights: [String: Double], today: Date, calendar: Calendar = .current) {
        let recentValues = Self.values(weights, from: -6, to: 0, today: today, calendar: calendar)
        let previousValues = Self.values(weights, from: -13, to: -7, today: today, calendar: calendar)
        recentCount = recentValues.count
        previousCount = previousValues.count
        let isEnough = recentValues.count >= Self.minimumCount && previousValues.count >= Self.minimumCount
        recent = isEnough ? Self.average(recentValues) : nil
        previous = isEnough ? Self.average(previousValues) : nil
    }

    /// 1 週間で何 % 変わったか
    var ratePct: Double? {
        guard let recent, let previous, previous > 0 else { return nil }
        return (recent - previous) / previous * 100
    }

    /// その日までの 7 日平均
    static func weekAverage(weights: [String: Double], endingOn day: Date, calendar: Calendar = .current) -> Double? {
        average(values(weights, from: -6, to: 0, today: day, calendar: calendar))
    }

    private static func values(_ weights: [String: Double], from: Int, to: Int, today: Date,
                               calendar: Calendar) -> [Double] {
        (from...to).compactMap { offset in
            weights[DayKey.make(DayKey.shift(today, by: offset, calendar: calendar), calendar: calendar)]
        }
    }

    private static func average(_ values: [Double]) -> Double? {
        values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
    }
}

/// 食べる量をどう変えるか。stepKcal が 0 なら今のまま
struct MealAdjustment: Equatable, Sendable {
    let text: String
    let stepKcal: Double

    static func make(goalRate: Double, ratePct: Double) -> MealAdjustment {
        if goalRate < 0 { return whileCutting(ratePct) }
        if goalRate > 0 { return whileGaining(ratePct) }
        if abs(ratePct) < 0.5 {
            return .init(text: "体重は保てています。体脂肪率と見た目の変化を見ましょう。", stepKcal: 0)
        }
        return .init(text: ratePct > 0 ? "少し増えています。" : "少し減っています。", stepKcal: 0)
    }

    private static func whileCutting(_ ratePct: Double) -> MealAdjustment {
        if ratePct < -1 {
            return .init(text: "落ちるのが速すぎます。筋肉が減りやすいので、少し増やしましょう。", stepKcal: 100)
        }
        if ratePct <= -0.3 {
            return .init(text: "ちょうどいいペースです。このまま続けましょう。", stepKcal: 0)
        }
        return .init(text: "ほとんど減っていません。記録もれがないか確かめ、2週間続くようなら少し減らします。", stepKcal: -100)
    }

    private static func whileGaining(_ ratePct: Double) -> MealAdjustment {
        if ratePct > 0.5 {
            return .init(text: "増え方が速めです。体脂肪がつきやすいので、少し減らします。", stepKcal: -100)
        }
        if ratePct < 0.1 {
            return .init(text: "増えていません。少し増やしましょう。", stepKcal: 100)
        }
        return .init(text: "ちょうどいいペースです。", stepKcal: 0)
    }
}
