import SwiftUI

public enum RubberBand {
    public static let stiffness: CGFloat = 0.55

    public static func give(_ overshoot: CGFloat, dimension: CGFloat) -> CGFloat {
        guard dimension > 0 else { return 0 }
        return overshoot * dimension * stiffness / (dimension + stiffness * abs(overshoot))
    }
}

public enum ReleaseSpring {
    public static let fastest: Double = 12

    public static func velocity(from offset: CGFloat, finger velocity: CGFloat) -> Double {
        guard abs(offset) >= 1 else { return 0 }
        return min(fastest, max(-fastest, Double(velocity / -offset)))
    }

    public static func home(from offset: CGFloat, finger velocity: CGFloat) -> Animation {
        .interpolatingSpring(duration: Motion.slideSeconds, bounce: Motion.slideBounce, initialVelocity: Self.velocity(from: offset, finger: velocity))
    }
}

public enum RowSwipe: Equatable {
    case check
    case delete

    public static let slop: CGFloat = 12
    public static let threshold: CGFloat = 72
    public static let limit: CGFloat = 108
    public static let keep: CGFloat = 36
    public static let flickTravel: CGFloat = 24
    public static let flickReach: CGFloat = 144

    public static func travel(_ translation: CGFloat) -> CGFloat {
        translation > 0 ? max(0, translation - slop) : min(0, translation + slop)
    }

    public static func offset(_ translation: CGFloat, canCheck: Bool) -> CGFloat {
        let travel = Self.travel(translation)
        let room = travel > 0 && !canCheck ? 0 : limit
        guard abs(travel) > room else { return travel }
        let past = RubberBand.give(abs(travel) - room, dimension: limit)
        return travel > 0 ? room + past : -room - past
    }

    public static func progress(_ offset: CGFloat) -> CGFloat {
        min(1, max(0, offset / threshold))
    }

    public static func armed(_ offset: CGFloat, canCheck: Bool) -> RowSwipe? {
        if offset >= threshold { return canCheck ? .check : nil }
        return offset <= -threshold ? .delete : nil
    }

    public static func outcome(_ translation: CGFloat, predicted: CGFloat, canCheck: Bool) -> RowSwipe? {
        let travel = Self.travel(translation)
        let side: CGFloat = travel < 0 ? -1 : 1
        let reach = Self.travel(predicted) * side
        let commits = abs(travel) >= threshold ? reach >= keep : abs(travel) >= flickTravel && reach >= flickReach
        guard commits else { return nil }
        if side < 0 { return .delete }
        return canCheck ? .check : nil
    }
}

public enum ToastPull {
    public static let threshold: CGFloat = 36
    public static let dimension: CGFloat = 60

    public static func offset(_ translation: CGFloat) -> CGFloat {
        translation >= 0 ? translation : RubberBand.give(translation, dimension: dimension)
    }

    public static func leaves(_ translation: CGFloat, predicted: CGFloat) -> Bool {
        translation > 0 && predicted >= threshold
    }
}

extension View {
    func reachOutset(_ distance: CGFloat = 14) -> some View {
        contentShape(Rectangle().inset(by: -distance))
    }
}

public extension View {
    func pullDownToDismiss(_ dismiss: @escaping () -> Void) -> some View {
        modifier(PullDownToDismiss(dismiss: dismiss))
    }
}

private struct PullDownToDismiss: ViewModifier {
    let dismiss: () -> Void

    @State private var pull: CGFloat = 0
    @State private var held = false
    @GestureState private var touching = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .offset(y: pull)
            .gesture(
                DragGesture(coordinateSpace: .global)
                    .updating($touching) { _, down, _ in down = true }
                    .onChanged { value in
                        held = true
                        pull = ToastPull.offset(value.translation.height)
                    }
                    .onEnded { value in
                        held = false
                        if ToastPull.leaves(value.translation.height, predicted: value.predictedEndTranslation.height) {
                            dismiss()
                        } else {
                            settle(velocity: value.velocity.height)
                        }
                    }
            )
            .onChange(of: touching) { _, down in
                guard !down else { return }
                Task { @MainActor in
                    guard !touching, held else { return }
                    held = false
                    settle(velocity: 0)
                }
            }
    }

    private func settle(velocity: CGFloat) {
        withAnimation(Motion.adjusted(ReleaseSpring.home(from: pull, finger: velocity), reduceMotion: reduceMotion)) { pull = 0 }
    }
}

public struct PressTouch: Equatable {
    public static let feelDelay: TimeInterval = 0.1
    public static let drift: CGFloat = 4
    static let margin: CGFloat = 10

    public private(set) var isInside = true
    public private(set) var isFelt = false
    public private(set) var isScrolled = false
    private var farthest: CGFloat = 0

    public init() {}

    public var sinks: Bool { isInside && !isScrolled }

    public mutating func move(to location: CGPoint, translation: CGSize, size: CGSize) {
        farthest = max(farthest, hypot(translation.width, translation.height))
        isInside = CGRect(origin: .zero, size: size).insetBy(dx: -Self.margin, dy: -Self.margin).contains(location)
    }

    public mutating func scroll() {
        isScrolled = true
    }

    public mutating func feelsHeld() -> Bool {
        farthest <= Self.drift && feels()
    }

    public mutating func feelsLifted() -> Bool {
        feels()
    }

    private mutating func feels() -> Bool {
        guard !isFelt, sinks else { return false }
        isFelt = true
        return true
    }
}
