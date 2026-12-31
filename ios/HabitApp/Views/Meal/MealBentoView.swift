import SwiftUI

/// お弁当箱。目標にどれだけ近いかを、おかずの高さで見せる。いっぱいになったら目標どおり
struct MealBentoView: View {
    let sum: MealMacros
    let target: MealMacros
    let isPast: Bool

    var body: some View {
        HStack(spacing: 8) {
            compartment(.carb)
            VStack(spacing: 8) {
                compartment(.protein)
                compartment(.fat)
            }
        }
        .frame(height: 300)
        .padding(8)
        .background(CountdownPalette.track, in: RoundedRectangle(cornerRadius: 22))
    }

    private func compartment(_ nutrient: MealNutrient) -> some View {
        MealCompartment(nutrient: nutrient, value: sum[nutrient], target: target[nutrient], isPast: isPast)
    }
}

private struct MealCompartment: View {
    let nutrient: MealNutrient
    let value: Double
    let target: Double
    let isPast: Bool

    private var isOver: Bool { MealAdvice.judge(nutrient, value: value, target: target) == .over }
    private var ratio: Double { target > 0 ? min(1, max(0, value / target)) : 0 }

    private var status: String {
        let left = target - value
        if isOver { return "\(MealNumber.whole(-left))g超過" }
        if left <= 0 { return "目標どおり" }
        return isPast ? "\(MealNumber.whole(left))g不足" : "あと\(MealNumber.whole(left))g"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 1) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(nutrient.label)
                    Spacer(minLength: 0)
                    Text(verbatim: "\(MealNumber.whole(value))/\(MealNumber.whole(target))g").monospacedDigit()
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                HStack(spacing: 3) {
                    if isOver { Image(systemName: "exclamationmark.triangle.fill").font(.footnote) }
                    Text(status).font(.headline)
                }
                .foregroundStyle(isOver ? MealPalette.over : Color.primary)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            pit
        }
        .background(CountdownPalette.card)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(nutrient.label)
        .accessibilityValue("\(status)。目標\(MealNumber.whole(target))gのうち\(MealNumber.whole(value))g")
    }

    private var pit: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                CountdownPalette.background
                MealTexture(nutrient: nutrient)
                    .background(nutrient.color)
                    .frame(height: geo.size.height * ratio)
                    .clipped()
                    .animation(.easeOut(duration: 0.4), value: ratio)
            }
        }
    }
}

/// ごはん粒、鮭の筋、卵焼きの断面。白を薄く重ねるだけにして、どの色にもなじませる
private struct MealTexture: View {
    let nutrient: MealNutrient

    var body: some View {
        Canvas { context, size in
            switch nutrient {
            case .carb: drawRice(context, size)
            case .protein: drawSalmon(context, size)
            case .fat: drawOmelette(context, size)
            case .kcal: break
            }
        }
    }

    private func drawRice(_ context: GraphicsContext, _ size: CGSize) {
        let grain = Path(ellipseIn: CGRect(x: -6, y: -3, width: 12, height: 6))
        var row = 0
        for y in stride(from: CGFloat(10), to: size.height + 10, by: 20) {
            for (column, x) in stride(from: CGFloat(row.isMultiple(of: 2) ? 10 : 22), to: size.width + 10, by: 24).enumerated() {
                var copy = context
                copy.translateBy(x: x, y: y)
                copy.rotate(by: .degrees(Double((row * 47 + column * 71) % 180)))
                copy.fill(grain, with: .color(.white.opacity((row + column).isMultiple(of: 2) ? 0.5 : 0.24)))
            }
            row += 1
        }
    }

    private func drawSalmon(_ context: GraphicsContext, _ size: CGSize) {
        let center = CGPoint(x: -size.width * 0.1, y: size.height * 1.3)
        for radius in stride(from: CGFloat(20), to: size.width * 1.3 + size.height * 1.3, by: 19) {
            let rect = CGRect(x: center.x - radius, y: center.y - radius * 0.7, width: radius * 2, height: radius * 1.4)
            context.stroke(Path(ellipseIn: rect), with: .color(.white.opacity(0.4)), lineWidth: 3)
        }
    }

    private func drawOmelette(_ context: GraphicsContext, _ size: CGSize) {
        // 下からそろえると、低いときも断面が見える
        for y in stride(from: size.height - 21, to: -21, by: -42) {
            for x in stride(from: CGFloat(21), to: size.width + 21, by: 42) {
                for (radius, opacity) in [(CGFloat(4), 0.5), (11, 0.5), (18, 0.28)] {
                    let rect = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
                    context.stroke(Path(ellipseIn: rect), with: .color(.white.opacity(opacity)), lineWidth: 2)
                }
            }
        }
    }
}
