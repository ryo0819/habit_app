import SwiftUI

/// 残り日数の画面とウィジェットで使う色（黒地に赤）
enum CountdownPalette {
    /// #FF4D42
    static let accent = Color(red: 1.0, green: 0.302, blue: 0.259)
    /// #17181D
    static let background = Color(red: 0.090, green: 0.094, blue: 0.114)
    /// #24262D
    static let card = Color(red: 0.141, green: 0.149, blue: 0.176)
    /// #3A3C44
    static let track = Color(red: 0.227, green: 0.235, blue: 0.267)
}

/// 細い横棒。過ぎた割合を赤で塗る。
struct ProgressBar: View {
    let fraction: Double
    var height: CGFloat = 8

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(CountdownPalette.track)
                Capsule().fill(CountdownPalette.accent)
                    .frame(width: geo.size.width * min(max(fraction, 0), 1))
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// 1年を1日1つの点で並べる。過ぎた日は赤、今日は白い輪。
struct YearDotsView: View {
    let progress: YearProgress
    var columns: Int = 30

    var body: some View {
        let rows = Int((Double(progress.length) / Double(columns)).rounded(.up))
        Canvas { context, size in
            let cell = min(size.width / CGFloat(columns), size.height / CGFloat(rows))
            let dot = cell * 0.74
            for i in 0..<progress.length {
                let rect = CGRect(x: CGFloat(i % columns) * cell + (cell - dot) / 2,
                                  y: CGFloat(i / columns) * cell + (cell - dot) / 2,
                                  width: dot, height: dot)
                let path = Path(ellipseIn: rect)
                context.fill(path, with: .color(i < progress.passed ? CountdownPalette.accent : CountdownPalette.track))
                if i == progress.passed {
                    context.stroke(path, with: .color(.white), lineWidth: max(1, cell * 0.14))
                }
            }
        }
        .aspectRatio(CGFloat(columns) / CGFloat(rows), contentMode: .fit)
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: "\(progress.year)年の\(progress.length)日のうち\(progress.passed)日が経過"))
    }
}
