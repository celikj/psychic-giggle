import SwiftUI

public struct HouseLock: View {
    let size: CGFloat
    let mood: LockMood
    let wear: LockWear
    let playful: Bool
    let tint: Color?

    @State private var blinks = false
    @State private var looksAway = false
    @State private var ducks = false
    @State private var tilt = 0.0
    @State private var isPlaying = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.tabVisible) private var tabVisible

    private var livesOn: Bool { !reduceMotion && tabVisible }

    public init(size: CGFloat, mood: LockMood, wear: LockWear = .nothing, playful: Bool = false, tint: Color? = nil) {
        self.size = size
        self.mood = mood
        self.wear = wear
        self.playful = playful
        self.tint = tint
    }

    public init(size: CGFloat, lit: Double = 0, open: Bool = false, wear: LockWear = .nothing, playful: Bool = false) {
        self.init(size: size, mood: .of(lit: lit, open: open), wear: wear, playful: playful)
    }

    public static func headroom(size: CGFloat, mood: LockMood, wear: LockWear) -> CGFloat {
        switch wear {
        case .nothing, .scarf: return mood == .open ? PeekPath.openHeadroom * PeekPath.unit(size: size) : 0
        case .beanie, .crown, .hat: return PeekPicture.headroom * PeekPath.unit(size: size)
        }
    }

    public func withHeadroom() -> some View {
        padding(.top, Self.headroom(size: size, mood: mood, wear: wear))
    }

    static var colors: PeekColors {
        PeekColors(
            body: PaletteToken.peek.uiColor,
            dark: PaletteToken.house.uiColor,
            visitor: PaletteToken.visitor.uiColor,
            glow: PaletteToken.visitorGlow.uiColor,
            shine: PaletteToken.houseScreen.uiColor
        )
    }

    public var body: some View {
        PeekFigure(size: size, mood: mood, wear: wear, colors: tint.map { PeekColors(body: UIColor($0)) } ?? Self.colors, blinks: blinks, looksAway: looksAway, ducks: ducks)
            .rotationEffect(.degrees(tilt), anchor: .bottom)
            .animation(Motion.adjusted(Motion.press, reduceMotion: reduceMotion), value: mood)
            .animation(Motion.adjusted(Motion.press, reduceMotion: reduceMotion), value: wear)
            .contentShape(Rectangle())
            .onTapGesture { tickle() }
            .allowsHitTesting(playful)
            .task(id: livesOn) { await live() }
            .accessibilityHidden(true)
    }

    private func tickle() {
        guard !isPlaying else { return }
        Haptic.light()
        guard !reduceMotion else { return }
        isPlaying = true
        Task {
            withAnimation(.easeOut(duration: Motion.blinkSeconds)) {
                tilt = -7
                ducks = true
            }
            try? await Task.sleep(for: .seconds(Motion.blinkSeconds))
            withAnimation(.easeInOut(duration: Motion.blinkSeconds)) { tilt = 6 }
            try? await Task.sleep(for: .seconds(Motion.blinkSeconds))
            withAnimation(Motion.slide) {
                tilt = 0
                ducks = false
            }
            isPlaying = false
        }
    }

    private func live() async {
        guard livesOn else {
            blinks = false
            looksAway = false
            return
        }
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(Double.random(in: 2.5...5.5)))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: Motion.blinkSeconds)) { blinks = true }
            try? await Task.sleep(for: .seconds(Motion.blinkSeconds))
            withAnimation(.easeIn(duration: Motion.blinkSeconds)) {
                blinks = false
                looksAway.toggle()
            }
        }
    }
}
