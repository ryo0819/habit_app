import XCTest
@testable import HabitApp

/// 目標・判定・提案の計算。目標の計算は、Web 版（tests/meal.test.ts）と同じ入力と答え
final class MealTests: XCTestCase {
    private let target = MealMacros(protein: 140, fat: 60, carb: 265, kcal: 2160)

    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return c
    }

    private func date(_ key: String) -> Date { DayKey.date(from: key, calendar: calendar)! }

    func testTargetMatchesWeb() {
        XCTAssertEqual(MealTargetPlan(.placeholder).target, target)

        let woman = MealProfileValues(sex: .female, age: 25, heightCm: 158, weightKg: 50, activity: 1.5, goalRate: -0.2)
        XCTAssertEqual(MealTargetPlan(woman).target, MealMacros(protein: 100, fat: 38, carb: 157, kcal: 1370))

        var gain = MealProfileValues.placeholder
        gain.goalRate = 0.07
        XCTAssertEqual(MealTargetPlan(gain).target, MealMacros(protein: 140, fat: 76, carb: 369, kcal: 2720))

        var adjusted = MealProfileValues.placeholder
        adjusted.adjustKcal = -100
        XCTAssertEqual(MealTargetPlan(adjusted).target.kcal, 2060)
    }

    func testProteinIgnoresWeightOverBMI25() {
        let p = MealProfileValues(age: 45, heightCm: 172, weightKg: 120, activity: 1.5, goalRate: -0.2)
        XCTAssertEqual(MealTargetPlan(p).target.protein, 148)
    }

    /// 減らしすぎを防ぐ：18歳未満と BMI 18.5 未満は減らさず、下限を下回らない
    func testNeverCutsTooMuch() {
        var minor = MealProfileValues.placeholder
        minor.age = 16
        let minorPlan = MealTargetPlan(minor)
        XCTAssertTrue(minorPlan.isMinor)
        XCTAssertEqual(minorPlan.target.kcal, minorPlan.tdee, accuracy: 5)

        let thin = MealProfileValues(sex: .female, age: 25, heightCm: 160, weightKg: 46, adjustKcal: -300)
        let thinPlan = MealTargetPlan(thin)
        XCTAssertTrue(thinPlan.isThin)
        XCTAssertEqual(thinPlan.target.kcal, thinPlan.tdee, accuracy: 5)

        let small = MealProfileValues(sex: .female, age: 60, heightCm: 150, weightKg: 45, activity: 1.5, goalRate: -0.2)
        let smallPlan = MealTargetPlan(small)
        XCTAssertTrue(smallPlan.isFloor)
        XCTAssertEqual(smallPlan.target.kcal, 1200)
    }

    func testAdviceText() {
        func today(_ protein: Double, _ fat: Double, _ carb: Double) -> String {
            let sum = MealMacros(protein: protein, fat: fat, carb: carb,
                                 kcal: MealMacros.kcal(protein: protein, fat: fat, carb: carb))
            return MealAdvice.text(sum: sum, target: target, isPast: false, hasEntries: true)
        }
        XCTAssertEqual(today(95, 20, 150), "たんぱく質はあと45g必要です。")
        XCTAssertEqual(today(95, 55, 150), "たんぱく質はあと45g必要です。脂質はあと5gなので、次は控えめに。")
        XCTAssertEqual(today(145, 68, 310),
                       "たんぱく質は目標に届きました。脂質は8g超えたので、次は少ないものを選びましょう。炭水化物は45g超えています。")
        let past = MealMacros(protein: 86, fat: 74, carb: 200, kcal: 1810)
        XCTAssertEqual(MealAdvice.text(sum: past, target: target, isPast: true, hasEntries: true),
                       "不足はたんぱく質54g。超過は脂質14g。")
        XCTAssertEqual(MealAdvice.text(sum: .zero, target: target, isPast: true, hasEntries: false),
                       "この日の記録はありません。")
    }

    func testFoodTable() {
        // Web 版のテストにも同じ数を書いてある。片方だけ表を直すと、どちらかが落ちる
        let totals = MealFoods.all.map(\.macros).total()
        XCTAssertEqual(MealFoods.all.count, 1485)
        XCTAssertEqual([totals.protein, totals.fat, totals.carb, totals.kcal].map { $0.rounded() },
                       [23255, 15298, 52217, 441071])
        XCTAssertEqual(Set(MealFoods.all.map(\.name)).count, MealFoods.all.count)
        XCTAssertTrue(MealFoods.all.allSatisfy { $0.macros.kcal > 0 })
        XCTAssertEqual(MealFoods.byName["ビール"]?.macros.kcal, 137)
        XCTAssertEqual(MealFoods.byName["鶏むねの照り焼き定食"]?.macros.kcal, 532)
        XCTAssertEqual(MealFoods.byName["鶏ささみ"]?.badge, "高たんぱく・低脂質")
        // 避ける食材の名前は、すべて選べるものに入っている
        let known = Set(MealFoods.avoidable.map(\.name))
        XCTAssertTrue(MealFoods.all.flatMap(\.contains).allSatisfy(known.contains))
    }

    func testFoodSearch() {
        func matches(_ name: String, _ query: String) -> Bool { MealFoods.matcher(for: query)(name) }
        XCTAssertTrue(matches("鮭おにぎり", "さけ"))
        XCTAssertTrue(matches("から揚げ", "カラ揚げ"))
        XCTAssertTrue(matches("白ごはん（少なめ）", "ご飯 少なめ"))
        XCTAssertTrue(matches("鶏のから揚げ定食（自炊）", "唐揚げ"))
        XCTAssertTrue(matches("牛丼（並）", ""))
        XCTAssertFalse(matches("牛丼（並）", "さけ"))
        XCTAssertTrue(matches("まぐろのにぎり", "寿司"))
        XCTAssertFalse(matches("鮭おにぎり", "寿司"))
        XCTAssertFalse(matches("たい焼き", "鯛"))
    }

    func testSuggestionsRespectRoomAndAvoid() throws {
        let morning = MealRoom(eaten: [], target: target, hour: 7)
        XCTAssertEqual(morning.mealsLeft, 3)
        XCTAssertEqual(morning.share.kcal, 720, accuracy: 0.001)
        let list = MealSuggest.list(for: morning, avoiding: ["鶏", "魚"], seed: "2026-12-31")
        XCTAssertGreaterThanOrEqual(list.count, 3)
        for suggestion in list {
            XCTAssertLessThanOrEqual(suggestion.macros.kcal, morning.remaining.kcal * 1.08)
            XCTAssertTrue(suggestion.parts.allSatisfy { $0.food.isAllowed(avoiding: ["鶏", "魚"]) })
        }
        XCTAssertEqual(Set(list.map(\.key)).count, list.count)

        // 夕方にたくさん残っていても、1 食の上限で考える
        let evening = MealRoom(eaten: [], target: target, hour: 18)
        XCTAssertTrue(evening.isCapped)
        let top = try XCTUnwrap(MealSuggest.list(for: evening, avoiding: [], seed: "2026-12-31").first)
        XCTAssertLessThanOrEqual(top.macros.fat * 9 / top.macros.kcal, 0.3)

        // 残りがわずかなら出さない
        let full = MealRoom(eaten: [MealEaten(meal: .lunch, total: target)], target: target, hour: 20)
        XCTAssertTrue(MealSuggest.list(for: full, avoiding: [], seed: "2026-12-31").isEmpty)
    }

    /// 日が変わると顔ぶれが変わり、肉・魚・主食・副菜が偏らない。Web 版と同じ並びになる
    func testSuggestionsVary() {
        let room = MealRoom(eaten: [], target: target, hour: 7)
        let list = MealSuggest.list(for: room, avoiding: [], seed: "2026-12-31")
        XCTAssertEqual(list.prefix(4).map(\.key), ["スタミナ丼（豚もも・にんにく）", "鶏むね肉の南蛮漬け", "ビビンバ（自炊）", "豚ヒレ肉"])
        XCTAssertEqual(list.map(\.key), MealSuggest.list(for: room, avoiding: [], seed: "2026-12-31").map(\.key))
        XCTAssertNotEqual(list.map(\.key), MealSuggest.list(for: room, avoiding: [], seed: "2027-01-01").map(\.key))

        let combos = list.filter { $0.parts.count > 1 }
        XCTAssertEqual(combos.count, 9)
        XCTAssertGreaterThanOrEqual(Set(combos.map { $0.parts[1].food.name }).count, 4)
        XCTAssertGreaterThanOrEqual(Set(combos.map { $0.parts[2].food.name }).count, 4)
    }

    func testDefaultMeal() {
        XCTAssertEqual(MealSuggest.defaultMeal(eaten: [], hour: 8), .breakfast)
        XCTAssertEqual(MealSuggest.defaultMeal(eaten: [], hour: 16), .snack)
        XCTAssertEqual(MealSuggest.defaultMeal(eaten: [], hour: 16, kcal: 500), .dinner)
        XCTAssertEqual(MealSuggest.defaultMeal(eaten: [], hour: 19), .dinner)
        let breakfast = MealEaten(meal: .breakfast, total: .zero)
        XCTAssertEqual(MealSuggest.defaultMeal(eaten: [breakfast], hour: nil), .lunch)
    }

    func testWeightTrendNeedsThreeEach() throws {
        var weights = ["2026-12-18": 71.0, "2026-12-20": 71, "2026-12-22": 71, "2026-12-26": 70.5, "2026-12-28": 70.5]
        XCTAssertNil(MealWeightTrend(weights: weights, today: date("2026-12-31"), calendar: calendar).ratePct)
        weights["2026-12-31"] = 70.5
        let trend = MealWeightTrend(weights: weights, today: date("2026-12-31"), calendar: calendar)
        XCTAssertEqual(try XCTUnwrap(trend.ratePct), -0.704, accuracy: 0.001)
    }

    func testAdjustment() {
        XCTAssertEqual(MealAdjustment.make(goalRate: -0.15, ratePct: -1.2).stepKcal, 100)
        XCTAssertEqual(MealAdjustment.make(goalRate: -0.15, ratePct: -0.7).stepKcal, 0)
        XCTAssertEqual(MealAdjustment.make(goalRate: -0.15, ratePct: 0).stepKcal, -100)
        XCTAssertEqual(MealAdjustment.make(goalRate: 0.07, ratePct: 0.8).stepKcal, -100)
        XCTAssertEqual(MealAdjustment.make(goalRate: 0, ratePct: 2).stepKcal, 0)
    }

    func testNumberParsing() {
        XCTAssertEqual(MealNumber.parse(" ７０．５ "), 70.5)
        XCTAssertEqual(MealNumber.parse("70,5"), 70.5)
        XCTAssertNil(MealNumber.parse(""))
        XCTAssertNil(MealNumber.parse("abc"))
        XCTAssertEqual(MealNumber.input(70), "70")
        XCTAssertEqual(MealNumber.input(17.8), "17.8")
    }

    func testNextTrainingAlternates() {
        let days = ["2026-12-26", "2026-12-28", "2026-12-31"]
        XCTAssertEqual(MealTaskList.nextTraining(before: "2026-12-31", trainedDays: days), "A")
        XCTAssertEqual(MealTaskList.nextTraining(before: "2027-01-01", trainedDays: days), "B")
    }
}
