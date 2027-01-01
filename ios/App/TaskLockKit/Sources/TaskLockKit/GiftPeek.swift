import SwiftUI

struct GiftPeek: View {
    static let size: CGFloat = 124

    let opened: Bool
    let wear: LockWear
    let open: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var wearsOverBow: LockWear { wear == .scarf ? .scarf : .nothing }
    private var bowFlies: Bool { opened && !reduceMotion }

    var body: some View {
        ZStack {
            GiftConfetti(thrown: opened)
            HouseLock(size: Self.size, mood: opened ? .open : .started, wear: opened ? wear : wearsOverBow, playful: opened)
            PeekBow(size: Self.size, colors: HouseLock.colors)
                .scaleEffect(bowFlies ? 1.4 : 1, anchor: .top)
                .rotationEffect(.degrees(bowFlies ? 18 : 0), anchor: .top)
                .offset(x: bowFlies ? 24 : 0, y: bowFlies ? -32 : 0)
                .opacity(opened ? 0 : 1)
                .animation(Motion.faded(.easeOut(duration: Motion.easeSeconds), reduceMotion: reduceMotion), value: opened)
                .allowsHitTesting(false)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, HouseLock.headroom(size: Self.size, mood: .open, wear: wear) + 12)
        .contentShape(Rectangle())
        .onTapGesture { if !opened { open() } }
        .accessibilityHidden(true)
    }
}

private struct GiftConfetti: View {
    private struct Piece {
        let x: CGFloat
        let y: CGFloat
        let turn: Double
        let color: Color
    }

    private static let pieces: [Piece] = [
        Piece(x: -104, y: -66, turn: 24, color: Palette.visitor),
        Piece(x: 108, y: -58, turn: -32, color: Palette.visitorGlow),
        Piece(x: -138, y: -30, turn: -48, color: Palette.peek),
        Piece(x: 140, y: -22, turn: 40, color: Palette.visitor),
        Piece(x: -98, y: -14, turn: 70, color: Palette.houseScreen),
        Piece(x: 102, y: -8, turn: 12, color: Palette.peek),
        Piece(x: -128, y: 16, turn: 18, color: Palette.visitorGlow),
        Piece(x: 130, y: 24, turn: -64, color: Palette.houseScreen),
        Piece(x: -102, y: 44, turn: -20, color: Palette.visitor),
        Piece(x: 104, y: 52, turn: 52, color: Palette.visitorGlow),
        Piece(x: -142, y: 62, turn: 58, color: Palette.houseScreen),
        Piece(x: 144, y: 70, turn: -14, color: Palette.peek),
    ]

    let thrown: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            ForEach(Self.pieces.indices, id: \.self) { index in
                let piece = Self.pieces[index]
                let landed = thrown || reduceMotion
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(piece.color)
                    .frame(width: 10, height: 5)
                    .rotationEffect(.degrees(landed ? piece.turn : 0))
                    .offset(x: landed ? piece.x : 0, y: landed ? piece.y : -20)
                    .opacity(thrown ? 1 : 0)
                    .animation(Motion.faded(Motion.fly.delay(Double(index) * Motion.flyStagger), reduceMotion: reduceMotion), value: thrown)
            }
        }
        .allowsHitTesting(false)
    }
}
