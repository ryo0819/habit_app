import SwiftUI
import UIKit

/// 指を動かした向き
enum SwipeDirection {
    case left, right
}

extension View {
    /// 画面の左端から右へスワイプしたときに呼ぶ
    func onLeftEdgeSwipe(perform action: @escaping () -> Void) -> some View {
        background(SwipeInstaller(kind: .leftEdge, isSwiping: .constant(false)) { _ in action() })
    }

    /// この View の上で横へスワイプしたときに呼ぶ。縦のスクロールと、画面の左端からのスワイプでは呼ばない。
    /// isSwiping は指を動かしている間と離した直後に true。スワイプがボタンのタップにもなるのを防ぐのに使う。
    func onHorizontalSwipe(isSwiping: Binding<Bool>,
                           perform action: @escaping (SwipeDirection) -> Void) -> some View {
        background(SwipeInstaller(kind: .horizontal, isSwiping: isSwiping, action: action))
    }
}

/// UIKit のジェスチャーを、この View を持つ画面（UIViewController の view）に付ける。
/// SwiftUI の DragGesture だと、一覧の縦スクロールを止めたり、スワイプした行のボタンまで押したりすることがあるため。
/// シートは別の画面なので、シートの上のスワイプには反応しない。
private struct SwipeInstaller: UIViewRepresentable {
    enum Kind {
        case leftEdge, horizontal
    }

    let kind: Kind
    let isSwiping: Binding<Bool>
    let action: (SwipeDirection) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(isSwiping: isSwiping, action: action)
    }

    func makeUIView(context: Context) -> SwipeInstallerView {
        let coordinator = context.coordinator
        switch kind {
        case .leftEdge:
            let edge = UIScreenEdgePanGestureRecognizer(target: coordinator,
                                                        action: #selector(Coordinator.edgePanned(_:)))
            edge.edges = .left
            return SwipeInstallerView(recognizer: edge)
        case .horizontal:
            let pan = UIPanGestureRecognizer(target: coordinator, action: #selector(Coordinator.panned(_:)))
            pan.maximumNumberOfTouches = 1
            pan.delegate = coordinator
            let view = SwipeInstallerView(recognizer: pan)
            coordinator.area = view
            return view
        }
    }

    func updateUIView(_ uiView: SwipeInstallerView, context: Context) {
        context.coordinator.isSwiping = isSwiping
        context.coordinator.action = action
    }

    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var isSwiping: Binding<Bool>
        var action: (SwipeDirection) -> Void
        /// 横のスワイプを受け付ける範囲
        weak var area: UIView?
        private var resetTask: Task<Void, Never>?

        init(isSwiping: Binding<Bool>, action: @escaping (SwipeDirection) -> Void) {
            self.isSwiping = isSwiping
            self.action = action
        }

        @objc func edgePanned(_ recognizer: UIScreenEdgePanGestureRecognizer) {
            if recognizer.state == .began { action(.right) }
        }

        @objc func panned(_ recognizer: UIPanGestureRecognizer) {
            switch recognizer.state {
            case .began:
                resetTask?.cancel()
                isSwiping.wrappedValue = true
            case .ended:
                finishSwipe(recognizer)
                resetSwiping()
            case .cancelled, .failed:
                resetSwiping()
            default:
                break
            }
        }

        private func finishSwipe(_ recognizer: UIPanGestureRecognizer) {
            let distance = recognizer.translation(in: recognizer.view).x
            // 短くはじいたときも拾えるように、指を離したときの勢いを足す
            let projected = distance + recognizer.velocity(in: recognizer.view).x * 0.1
            // 途中で引き返したときは移らない
            guard abs(projected) >= 60, (distance < 0) == (projected < 0) else { return }
            action(projected < 0 ? .left : .right)
        }

        /// 指を離したときのタップの処理が済むまで、少し待ってから戻す
        private func resetSwiping() {
            resetTask = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(100))
                guard !Task.isCancelled else { return }
                self?.isSwiping.wrappedValue = false
            }
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard let area else { return false }
            return area.bounds.contains(touch.location(in: area))
        }

        /// 横向きの動きだけを受け取り、縦は一覧のスクロールに任せる
        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return true }
            let velocity = pan.velocity(in: pan.view)
            return abs(velocity.x) > abs(velocity.y) * 1.5
        }

        /// 左端からのスワイプ（メニュー）を優先する
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRequireFailureOf otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            otherGestureRecognizer is UIScreenEdgePanGestureRecognizer
        }
    }
}

/// 画面に載ったときに、いちばん近い UIViewController の view へジェスチャーを付ける。自分はタッチを受けない。
private final class SwipeInstallerView: UIView {
    private let recognizer: UIGestureRecognizer

    init(recognizer: UIGestureRecognizer) {
        self.recognizer = recognizer
        super.init(frame: .zero)
        isUserInteractionEnabled = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) は使わない")
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        recognizer.view?.removeGestureRecognizer(recognizer)
        guard window != nil else { return }
        var responder: UIResponder? = next
        while let current = responder {
            if let controller = current as? UIViewController {
                controller.view.addGestureRecognizer(recognizer)
                return
            }
            responder = current.next
        }
    }
}
