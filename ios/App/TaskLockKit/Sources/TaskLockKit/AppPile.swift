import SwiftUI

public struct AppPileLayout: Equatable {
    public struct Spot: Equatable {
        public let x: CGFloat
        public let y: CGFloat
        public let turn: Double
    }

    public static let widest: CGFloat = 430
    public static let stripHeight: CGFloat = 200

    static let pile: [Spot] = [
        Spot(x: -0.341, y: 0.144, turn: -9), Spot(x: 0.341, y: 0.156, turn: 12), Spot(x: -0.167, y: 0.206, turn: 6),
        Spot(x: 0.172, y: 0.219, turn: -7), Spot(x: -0.423, y: 0.381, turn: 11), Spot(x: -0.244, y: 0.406, turn: -4),
        Spot(x: 0.244, y: 0.4, turn: 8), Spot(x: 0.428, y: 0.388, turn: -10), Spot(x: 0.003, y: 0.406, turn: 3),
    ]
    static let flight: [Spot] = [
        Spot(x: -0.377, y: -0.19, turn: -14), Spot(x: 0.377, y: -0.15, turn: 15), Spot(x: -0.233, y: -0.37, turn: 9),
        Spot(x: 0.233, y: -0.39, turn: -11), Spot(x: -0.413, y: 0.15, turn: 12), Spot(x: -0.254, y: 0.02, turn: -8),
        Spot(x: 0.262, y: 0.02, turn: 8), Spot(x: 0.413, y: 0.21, turn: -12), Spot(x: 0.003, y: -0.45, turn: 4),
    ]

    public let size: CGSize
    public let opened: Bool

    public init(size: CGSize, opened: Bool) {
        self.size = CGSize(width: min(size.width, Self.widest), height: size.height)
        self.opened = opened
    }

    private var isStrip: Bool { size.height < Self.stripHeight }

    public var count: Int { isStrip ? Self.pile.count - 1 : Self.pile.count }
    public var tile: CGFloat { isStrip ? size.height * 0.27 : size.height * 0.206 }
    public var lock: CGFloat { size.height * (isStrip ? 0.56 : 0.4875) }
    public var lockOffset: CGFloat { size.height * (opened ? (isStrip ? 0.04 : 0.13) : -0.147) }

    public func spot(_ index: Int) -> Spot {
        (opened ? Self.flight : Self.pile)[index]
    }

    public func offset(_ index: Int) -> CGSize {
        CGSize(width: spot(index).x * size.width, height: spot(index).y * size.height)
    }
}

public struct AppPile: View {
    private static let symbols = ["play.fill", "heart.fill", "message.fill", "camera.fill", "music.note", "gamecontroller.fill", "bag.fill", "globe", "chart.bar.fill"]
    private static let colors = [Palette.sky, Palette.danger, Palette.done, Palette.amber, Palette.purple, Palette.houseScreen, Palette.streak, Palette.done, Palette.sky]
    private static let shades = [0.14, 0.18, 0.2, 0.14, 0.2, 0.17, 0.2, 0.14, 0.14]

    let mood: LockMood
    let opened: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(mood: LockMood = .started, opened: Bool = false) {
        self.mood = mood
        self.opened = opened
    }

    public var body: some View {
        GeometryReader { proxy in
            let layout = AppPileLayout(size: proxy.size, opened: opened)
            ZStack {
                ForEach(0..<layout.count, id: \.self) { index in
                    tile(index, side: layout.tile)
                        .rotationEffect(.degrees(layout.spot(index).turn))
                        .offset(layout.offset(index))
                        .animation(Motion.adjusted(Motion.fly.delay(Double(index) * Motion.flyStagger), reduceMotion: reduceMotion), value: opened)
                }
                HouseLock(size: layout.lock, mood: opened ? .open : mood)
                    .offset(y: layout.lockOffset)
                    .animation(Motion.adjusted(Motion.press, reduceMotion: reduceMotion), value: opened)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .accessibilityHidden(true)
    }

    private func tile(_ index: Int, side: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: side * 0.26, style: .continuous)
        return ZStack {
            shape.fill(Palette.house)
            shape.fill(Palette.houseScreen.opacity(Self.shades[index])).opacity(opened ? 0 : 1)
            shape.fill(Self.colors[index]).opacity(opened ? 1 : 0)
            Image(systemName: Self.symbols[index])
                .font(.system(size: side * 0.42, weight: .semibold))
                .foregroundStyle(opened ? Palette.house : Palette.houseScreen.opacity(0.5))
        }
        .frame(width: side, height: side)
    }
}
