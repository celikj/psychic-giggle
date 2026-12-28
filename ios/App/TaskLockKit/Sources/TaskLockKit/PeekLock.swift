import SwiftUI

public enum LockMood: String, CaseIterable, Equatable, Sendable {
    case locked
    case started
    case almost
    case open
    case strict
    case asleep

    public static func of(lit: Double, open: Bool) -> LockMood {
        if open { return .open }
        if lit < 0.15 { return .locked }
        return lit < 0.66 ? .started : .almost
    }

    var isInTheDark: Bool {
        switch self {
        case .locked, .started, .strict: return true
        case .almost, .open, .asleep: return false
        }
    }
}

public struct HouseLock: View {
    let size: CGFloat
    let mood: LockMood

    @State private var blinks = false
    @State private var looksAway = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(size: CGFloat, mood: LockMood) {
        self.size = size
        self.mood = mood
    }

    public init(size: CGFloat, lit: Double = 0, open: Bool = false) {
        self.init(size: size, mood: .of(lit: lit, open: open))
    }

    private var unit: CGFloat { size * 1.4 / LockArt.height }

    public var body: some View {
        ZStack {
            shackle
            visitorOutside
            LockArt { $0.addRoundedRect(in: CGRect(x: 22, y: 70, width: 116, height: 100), cornerSize: CGSize(width: 30, height: 30), style: .continuous) }
                .fill(Palette.accent)
            LockArt(LockArt.keyhole).fill(Palette.house)
            LockArt(LockArt.keyhole).fill(Palette.visitorGlow).opacity(mood == .open ? 1 : 0)
            LockArt(LockArt.keyhole).fill(Palette.visitorGlow.opacity(0.4)).opacity(mood == .almost ? 1 : 0)
            inside.clipShape(LockArt(LockArt.keyhole))
            hands
            bolt
            snore
        }
        .frame(width: LockArt.width * unit, height: LockArt.height * unit)
        .animation(Motion.adjusted(Motion.press, reduceMotion: reduceMotion), value: mood)
        .task(id: reduceMotion) { await live() }
        .accessibilityHidden(true)
    }

    private func live() async {
        guard !reduceMotion else {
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

    private var shackle: some View {
        let open = mood == .open
        let hoop = LockArt {
            $0.move(to: CGPoint(x: 52, y: 80))
            $0.addLine(to: CGPoint(x: 52, y: 48))
            $0.addArc(center: CGPoint(x: 80, y: 48), radius: 28, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
            $0.addLine(to: CGPoint(x: 108, y: 80))
        }
        let style = StrokeStyle(lineWidth: 14 * unit)
        return ZStack {
            hoop.stroke(Palette.accent, style: style)
            hoop.stroke(Palette.house.opacity(0.14), style: style)
        }
        .rotationEffect(.degrees(open ? -32 : 0), anchor: LockArt.anchor(52, 72))
        .offset(x: open ? -6 * unit : 0, y: open ? -4 * unit : 0)
    }

    private var visitorOutside: some View {
        ZStack {
            LockArt {
                $0.move(to: CGPoint(x: 66, y: 52))
                $0.addLine(to: CGPoint(x: 46, y: 34))
                $0.move(to: CGPoint(x: 110, y: 52))
                $0.addLine(to: CGPoint(x: 130, y: 34))
            }
            .stroke(Palette.visitor, style: StrokeStyle(lineWidth: 8 * unit, lineCap: .round))
            LockVisitor(unit: unit, x: 88, y: 48, radius: 24, eyeLine: 46, eye: 4.6, face: .cheering, blinks: blinks)
        }
        .offset(y: mood == .open ? 0 : 64 * unit)
    }

    private var inside: some View {
        ZStack {
            LockVisitor(unit: unit, x: 80, y: 112, radius: 23, eyeLine: 110, eye: 4.2, face: .smiling, blinks: blinks)
                .offset(y: mood == .almost ? 0 : 90 * unit)
            LockVisitor(unit: unit, x: 80, y: 128, radius: 23, eyeLine: 126, eye: 4, face: .sleeping, blinks: false)
                .offset(y: mood == .asleep ? 0 : 90 * unit)
            eyesInTheDark
                .opacity(mood.isInTheDark ? 1 : 0)
        }
    }

    private var eyesInTheDark: some View {
        let height: CGFloat = mood == .started ? 105 : (mood == .strict ? 109 : 108)
        let radius: CGFloat = mood == .started ? 10 : (mood == .strict ? 8 : 7)
        let pupil: CGFloat = mood == .started ? 5 : 3.5
        let side: CGFloat = looksAway ? -2.5 : 2.5
        let look = mood == .started ? CGSize(width: 0, height: -3) : (mood == .strict ? CGSize(width: 0, height: 1) : CGSize(width: side, height: 1))
        return ZStack {
            ForEach([69, 91] as [CGFloat], id: \.self) { x in
                LockArt.dot(x, height, radius).fill(Palette.visitor)
                LockArt.dot(x + look.width, height + look.height, pupil).fill(Palette.house)
            }
            LockArt {
                $0.move(to: CGPoint(x: 54, y: 94))
                $0.addLine(to: CGPoint(x: 80, y: 107))
                $0.addLine(to: CGPoint(x: 106, y: 94))
                $0.closeSubpath()
            }
            .fill(Palette.house)
            .opacity(mood == .strict ? 1 : 0)
        }
        .scaleEffect(y: blinks ? 0.1 : 1, anchor: LockArt.anchor(80, height))
    }

    private var hands: some View {
        LockArt {
            $0.addEllipse(in: CGRect(x: 50, y: 115, width: 14, height: 14))
            $0.addEllipse(in: CGRect(x: 96, y: 115, width: 14, height: 14))
        }
        .fill(Palette.visitor)
        .opacity(mood == .started || mood == .almost ? 1 : 0)
    }

    private var bolt: some View {
        let bar = LockArt {
            $0.move(to: CGPoint(x: 30, y: 139))
            $0.addLine(to: CGPoint(x: 130, y: 139))
        }
        let style = StrokeStyle(lineWidth: 10 * unit, lineCap: .round)
        return ZStack {
            bar.stroke(Palette.accent, style: style)
            bar.stroke(Palette.house.opacity(0.4), style: style)
            ForEach([30, 130] as [CGFloat], id: \.self) { x in
                LockArt.dot(x, 139, 5).fill(Palette.houseScreen)
            }
        }
        .opacity(mood == .strict ? 1 : 0)
    }

    private var snore: some View {
        LockArt {
            for (x, y, side) in [(126, 54, 11), (144, 32, 8)] as [(CGFloat, CGFloat, CGFloat)] {
                $0.move(to: CGPoint(x: x, y: y))
                $0.addLine(to: CGPoint(x: x + side, y: y))
                $0.addLine(to: CGPoint(x: x, y: y + side * 1.2))
                $0.addLine(to: CGPoint(x: x + side, y: y + side * 1.2))
            }
        }
        .stroke(style: StrokeStyle(lineWidth: 3.5 * unit, lineCap: .round, lineJoin: .round))
        .foregroundStyle(Palette.textTertiary)
        .opacity(mood == .asleep ? 1 : 0)
    }
}

private struct LockVisitor: View {
    enum Face {
        case smiling
        case cheering
        case sleeping
    }

    let unit: CGFloat
    let x: CGFloat
    let y: CGFloat
    let radius: CGFloat
    let eyeLine: CGFloat
    let eye: CGFloat
    let face: Face
    let blinks: Bool

    var body: some View {
        ZStack {
            LockArt { [x, y, radius] in
                $0.move(to: CGPoint(x: x, y: y - radius + 2))
                $0.addQuadCurve(to: CGPoint(x: x + 5, y: y - radius - 11), control: CGPoint(x: x - 3, y: y - radius - 7))
            }
            .stroke(Palette.visitor, style: StrokeStyle(lineWidth: 5 * unit, lineCap: .round))
            LockArt { [x, y, radius] in
                $0.move(to: CGPoint(x: x - radius, y: y + 50))
                $0.addLine(to: CGPoint(x: x - radius, y: y))
                $0.addArc(center: CGPoint(x: x, y: y), radius: radius, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
                $0.addLine(to: CGPoint(x: x + radius, y: y + 50))
                $0.closeSubpath()
            }
            .fill(Palette.visitor)
            if face != .sleeping {
                LockArt.dot(x - 16, eyeLine + 7, 3).fill(Palette.visitorGlow)
                LockArt.dot(x + 16, eyeLine + 7, 3).fill(Palette.visitorGlow)
            }
            eyes
            mouth
        }
    }

    @ViewBuilder private var eyes: some View {
        if face == .sleeping {
            LockArt { [x, eyeLine] in
                for start in [x - 14, x + 4] {
                    $0.move(to: CGPoint(x: start, y: eyeLine - 1))
                    $0.addQuadCurve(to: CGPoint(x: start + 10, y: eyeLine - 1), control: CGPoint(x: start + 5, y: eyeLine + 4))
                }
            }
            .stroke(Palette.house, style: StrokeStyle(lineWidth: 3.5 * unit, lineCap: .round))
        } else {
            ZStack {
                ForEach([-9.5, 9.5] as [CGFloat], id: \.self) { side in
                    LockArt.dot(x + side, eyeLine, eye).fill(Palette.house)
                    LockArt.dot(x + side + 1.5, eyeLine - 1.5, 1.4).fill(Palette.houseScreen)
                }
            }
            .scaleEffect(y: blinks ? 0.1 : 1, anchor: LockArt.anchor(x, eyeLine))
        }
    }

    @ViewBuilder private var mouth: some View {
        switch face {
        case .smiling:
            LockArt { [x, eyeLine] in
                $0.move(to: CGPoint(x: x - 5, y: eyeLine + 8))
                $0.addQuadCurve(to: CGPoint(x: x + 5, y: eyeLine + 8), control: CGPoint(x: x, y: eyeLine + 13))
            }
            .stroke(Palette.house, style: StrokeStyle(lineWidth: 3 * unit, lineCap: .round))
        case .cheering:
            LockArt { [x, eyeLine] in
                $0.move(to: CGPoint(x: x - 7.5, y: eyeLine + 5.5))
                $0.addQuadCurve(to: CGPoint(x: x + 7.5, y: eyeLine + 5.5), control: CGPoint(x: x, y: eyeLine + 20))
                $0.closeSubpath()
            }
            .fill(Palette.house)
        case .sleeping:
            LockArt.dot(x, eyeLine + 9, 2.5).fill(Palette.house)
        }
    }
}

private struct LockArt: Shape {
    static let width: CGFloat = 160
    static let height: CGFloat = 176

    let draw: @Sendable (inout Path) -> Void

    init(_ draw: @escaping @Sendable (inout Path) -> Void) {
        self.draw = draw
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        draw(&path)
        let scale = rect.width / Self.width
        return path.applying(CGAffineTransform(a: scale, b: 0, c: 0, d: scale, tx: rect.minX, ty: rect.minY))
    }

    static func dot(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat) -> LockArt {
        LockArt { $0.addEllipse(in: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)) }
    }

    static func anchor(_ x: CGFloat, _ y: CGFloat) -> UnitPoint {
        UnitPoint(x: x / width, y: y / height)
    }

    static let keyhole: @Sendable (inout Path) -> Void = { path in
        path.move(to: CGPoint(x: 66, y: 128))
        path.addArc(center: CGPoint(x: 80, y: 107.3), radius: 25, startAngle: .degrees(124.1), endAngle: .degrees(415.9), clockwise: false)
        path.addLine(to: CGPoint(x: 101, y: 152))
        path.addQuadCurve(to: CGPoint(x: 97, y: 157), control: CGPoint(x: 102.2, y: 157))
        path.addLine(to: CGPoint(x: 63, y: 157))
        path.addQuadCurve(to: CGPoint(x: 59, y: 152), control: CGPoint(x: 57.8, y: 157))
        path.closeSubpath()
    }
}
