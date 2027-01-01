import SwiftUI
import UIKit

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

    public static func of(itemsLeft: Int) -> LockMood {
        switch itemsLeft {
        case ...0: return .open
        case 1: return .almost
        case 2: return .started
        default: return .locked
        }
    }

    var isInTheDark: Bool {
        switch self {
        case .locked, .started, .strict: return true
        case .almost, .open, .asleep: return false
        }
    }
}

public enum LockWear: String, CaseIterable, Equatable, Sendable {
    case nothing
    case scarf
    case beanie
    case crown
    case hat

    public static let forStreaks: [LockWear] = [.scarf, .beanie, .crown]

    public static func of(streak: Int) -> LockWear {
        forStreaks.last { streak >= $0.streakNeeded } ?? .nothing
    }

    public static func worn(streak: Int, hat: PeekHat?, on day: String) -> LockWear {
        hat?.isWorn(on: day) == true ? .hat : .of(streak: streak)
    }

    public var streakNeeded: Int {
        switch self {
        case .nothing, .hat: return 0
        case .scarf: return 7
        case .beanie: return 30
        case .crown: return 100
        }
    }

    public static func daysToNext(streak: Int) -> Int? {
        forStreaks.map(\.streakNeeded).first { $0 > streak }.map { $0 - max(0, streak) }
    }
}

public enum PeekHat: String, Equatable, Sendable {
    case january
    case always

    public static func isJanuary(_ day: String) -> Bool {
        let parts = day.split(separator: "-")
        return parts.count == 3 && parts[1] == "01"
    }

    public func isWorn(on day: String) -> Bool {
        self == .always || Self.isJanuary(day)
    }
}

enum PeekPath {
    static let width: CGFloat = 160
    static let height: CGFloat = 176
    static let hoopWidth: CGFloat = 14
    static let openHeadroom: CGFloat = 4

    static func unit(size: CGFloat) -> CGFloat { size * 1.4 / height }

    static func body(_ path: inout Path) {
        path.addRoundedRect(in: CGRect(x: 22, y: 70, width: 116, height: 100), cornerSize: CGSize(width: 30, height: 30), style: .continuous)
    }

    static func hoop(_ path: inout Path) {
        path.move(to: CGPoint(x: 52, y: 80))
        path.addLine(to: CGPoint(x: 52, y: 48))
        path.addArc(center: CGPoint(x: 80, y: 48), radius: 28, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
        path.addLine(to: CGPoint(x: 108, y: 80))
    }

    static func keyhole(_ path: inout Path) {
        path.move(to: CGPoint(x: 66, y: 128))
        path.addArc(center: CGPoint(x: 80, y: 107.3), radius: 25, startAngle: .degrees(124.1), endAngle: .degrees(415.9), clockwise: false)
        path.addLine(to: CGPoint(x: 101, y: 152))
        path.addQuadCurve(to: CGPoint(x: 97, y: 157), control: CGPoint(x: 102.2, y: 157))
        path.addLine(to: CGPoint(x: 63, y: 157))
        path.addQuadCurve(to: CGPoint(x: 59, y: 152), control: CGPoint(x: 57.8, y: 157))
        path.closeSubpath()
    }

    static func hands(_ path: inout Path) {
        path.addEllipse(in: CGRect(x: 50, y: 115, width: 14, height: 14))
        path.addEllipse(in: CGRect(x: 96, y: 115, width: 14, height: 14))
    }

    static func raisedArms(_ path: inout Path) {
        path.move(to: CGPoint(x: 66, y: 52))
        path.addLine(to: CGPoint(x: 46, y: 34))
        path.move(to: CGPoint(x: 110, y: 52))
        path.addLine(to: CGPoint(x: 130, y: 34))
    }

    static func frown(_ path: inout Path) {
        path.move(to: CGPoint(x: 54, y: 94))
        path.addLine(to: CGPoint(x: 80, y: 107))
        path.addLine(to: CGPoint(x: 106, y: 94))
        path.closeSubpath()
    }

    static func bolt(_ path: inout Path) {
        path.move(to: CGPoint(x: 30, y: 139))
        path.addLine(to: CGPoint(x: 130, y: 139))
    }

    static func snore(_ path: inout Path) {
        for (x, y, side) in [(126, 54, 11), (144, 32, 8)] as [(CGFloat, CGFloat, CGFloat)] {
            path.move(to: CGPoint(x: x, y: y))
            path.addLine(to: CGPoint(x: x + side, y: y))
            path.addLine(to: CGPoint(x: x, y: y + side * 1.2))
            path.addLine(to: CGPoint(x: x + side, y: y + side * 1.2))
        }
    }

    static func dot(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ path: inout Path) {
        path.addEllipse(in: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
    }

    static func tuft(_ x: CGFloat, _ top: CGFloat, _ path: inout Path) {
        path.move(to: CGPoint(x: x, y: top + 2))
        path.addQuadCurve(to: CGPoint(x: x + 5, y: top - 11), control: CGPoint(x: x - 3, y: top - 7))
    }

    static func visitor(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ path: inout Path) {
        path.move(to: CGPoint(x: x - radius, y: y + 50))
        path.addLine(to: CGPoint(x: x - radius, y: y))
        path.addArc(center: CGPoint(x: x, y: y), radius: radius, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
        path.addLine(to: CGPoint(x: x + radius, y: y + 50))
        path.closeSubpath()
    }

    static func closedEyes(_ x: CGFloat, _ y: CGFloat, _ path: inout Path) {
        for start in [x - 14, x + 4] {
            path.move(to: CGPoint(x: start, y: y - 1))
            path.addQuadCurve(to: CGPoint(x: start + 10, y: y - 1), control: CGPoint(x: start + 5, y: y + 4))
        }
    }

    static func smile(_ x: CGFloat, _ y: CGFloat, _ path: inout Path) {
        path.move(to: CGPoint(x: x - 5, y: y + 8))
        path.addQuadCurve(to: CGPoint(x: x + 5, y: y + 8), control: CGPoint(x: x, y: y + 13))
    }

    static func cheer(_ x: CGFloat, _ y: CGFloat, _ path: inout Path) {
        path.move(to: CGPoint(x: x - 7.5, y: y + 5.5))
        path.addQuadCurve(to: CGPoint(x: x + 7.5, y: y + 5.5), control: CGPoint(x: x, y: y + 20))
        path.closeSubpath()
    }

    static func scarf(_ path: inout Path) {
        path.addRoundedRect(in: CGRect(x: 36, y: 62, width: 92, height: 15), cornerSize: CGSize(width: 7.5, height: 7.5))
        path.addRoundedRect(in: CGRect(x: 113, y: 66, width: 14, height: 36), cornerSize: CGSize(width: 5, height: 5))
    }

    static func scarfStripes(_ path: inout Path) {
        path.addRect(CGRect(x: 113, y: 88, width: 14, height: 5))
        path.addRect(CGRect(x: 58, y: 62, width: 6, height: 15))
        path.addRect(CGRect(x: 78, y: 62, width: 6, height: 15))
    }

    static func beanie(_ path: inout Path) {
        path.move(to: CGPoint(x: 54, y: 20))
        path.addCurve(to: CGPoint(x: 106, y: 20), control1: CGPoint(x: 54, y: -16), control2: CGPoint(x: 106, y: -16))
        path.closeSubpath()
    }

    static func beanieTrim(_ path: inout Path) {
        path.addRoundedRect(in: CGRect(x: 50, y: 14, width: 60, height: 13), cornerSize: CGSize(width: 6.5, height: 6.5))
        dot(80, -9, 7, &path)
    }

    static func crown(_ path: inout Path) {
        path.move(to: CGPoint(x: 54, y: 24))
        path.addLine(to: CGPoint(x: 50, y: -4))
        path.addLine(to: CGPoint(x: 66, y: 8))
        path.addLine(to: CGPoint(x: 80, y: -11))
        path.addLine(to: CGPoint(x: 94, y: 8))
        path.addLine(to: CGPoint(x: 110, y: -4))
        path.addLine(to: CGPoint(x: 106, y: 24))
        path.closeSubpath()
    }

    static func crownStones(_ path: inout Path) {
        for x in [66, 80, 94] as [CGFloat] { dot(x, 17, 3, &path) }
    }

    static func hat(_ path: inout Path) {
        path.move(to: CGPoint(x: 54, y: 20))
        path.addCurve(to: CGPoint(x: 84, y: -17), control1: CGPoint(x: 54, y: 1), control2: CGPoint(x: 64, y: -17))
        path.addCurve(to: CGPoint(x: 122, y: 8), control1: CGPoint(x: 106, y: -17), control2: CGPoint(x: 120, y: -7))
        path.addCurve(to: CGPoint(x: 105, y: 7), control1: CGPoint(x: 115, y: 2), control2: CGPoint(x: 109, y: 3))
        path.addLine(to: CGPoint(x: 106, y: 20))
        path.closeSubpath()
    }

    static func bowTails(_ path: inout Path) {
        path.move(to: CGPoint(x: 80, y: 21))
        path.addLine(to: CGPoint(x: 66, y: 42))
        path.move(to: CGPoint(x: 80, y: 21))
        path.addLine(to: CGPoint(x: 94, y: 42))
    }

    static func bowLoops(_ path: inout Path) {
        path.move(to: CGPoint(x: 80, y: 20))
        path.addCurve(to: CGPoint(x: 48, y: 16), control1: CGPoint(x: 68, y: -2), control2: CGPoint(x: 46, y: -2))
        path.addCurve(to: CGPoint(x: 80, y: 20), control1: CGPoint(x: 49, y: 32), control2: CGPoint(x: 68, y: 30))
        path.closeSubpath()
        path.move(to: CGPoint(x: 80, y: 20))
        path.addCurve(to: CGPoint(x: 112, y: 16), control1: CGPoint(x: 92, y: -2), control2: CGPoint(x: 114, y: -2))
        path.addCurve(to: CGPoint(x: 80, y: 20), control1: CGPoint(x: 111, y: 32), control2: CGPoint(x: 92, y: 30))
        path.closeSubpath()
    }

    static func bowFolds(_ path: inout Path) {
        path.move(to: CGPoint(x: 74, y: 18))
        path.addQuadCurve(to: CGPoint(x: 60, y: 14), control: CGPoint(x: 67, y: 14))
        path.move(to: CGPoint(x: 86, y: 18))
        path.addQuadCurve(to: CGPoint(x: 100, y: 14), control: CGPoint(x: 93, y: 14))
    }

    static func hatFold(_ path: inout Path) {
        path.move(to: CGPoint(x: 105, y: 7))
        path.addCurve(to: CGPoint(x: 89, y: -6), control1: CGPoint(x: 103, y: 0), control2: CGPoint(x: 97, y: -5))
    }

    static func hatTrim(_ path: inout Path) {
        path.addRoundedRect(in: CGRect(x: 48.5, y: 13, width: 63, height: 14), cornerSize: CGSize(width: 7, height: 7))
        dot(122, 9, 8, &path)
    }
}

struct PeekColors {
    var body: UIColor
    var dark = UIColor(red: 0x12 / 255, green: 0x10 / 255, blue: 0x0F / 255, alpha: 1)
    var visitor = UIColor(red: 1, green: 0xD2 / 255, blue: 0x7A / 255, alpha: 1)
    var glow = UIColor(red: 0xF5 / 255, green: 0x9A / 255, blue: 0x4A / 255, alpha: 1)
    var shine = UIColor(red: 0xFB / 255, green: 0xF1 / 255, blue: 0xE8 / 255, alpha: 1)
    var snore = UIColor.secondaryLabel
    var scarf = UIColor(red: 0x38 / 255, green: 0xBD / 255, blue: 0xF8 / 255, alpha: 1)
    var beanie = UIColor(red: 0xA8 / 255, green: 0x55 / 255, blue: 0xF7 / 255, alpha: 1)
    var crown = UIColor(red: 0xFB / 255, green: 0xBF / 255, blue: 0x24 / 255, alpha: 1)
    var hat = UIColor(red: 0xA5 / 255, green: 0x0F / 255, blue: 0x2A / 255, alpha: 1)
    var hatEdge = UIColor(red: 0xD9 / 255, green: 0xB7 / 255, blue: 0x9A / 255, alpha: 1)
}

struct PeekFigure: View {
    let size: CGFloat
    let mood: LockMood
    let wear: LockWear
    let colors: PeekColors
    var blinks = false
    var looksAway = false
    var ducks = false

    private var unit: CGFloat { PeekPath.unit(size: size) }

    private func fill(_ color: UIColor, _ draw: @escaping @Sendable (inout Path) -> Void) -> some View {
        PeekShape(draw: draw).fill(Color(uiColor: color))
    }

    private func line(_ color: UIColor, _ width: CGFloat, cap: CGLineCap = .round, _ draw: @escaping @Sendable (inout Path) -> Void) -> some View {
        PeekShape(draw: draw).stroke(Color(uiColor: color), style: StrokeStyle(lineWidth: width * unit, lineCap: cap, lineJoin: .round))
    }

    private func anchor(_ x: CGFloat, _ y: CGFloat) -> UnitPoint {
        UnitPoint(x: x / PeekPath.width, y: y / PeekPath.height)
    }

    var body: some View {
        ZStack {
            hoop
            visitorOutside
            fill(colors.body, PeekPath.body)
            fill(colors.dark, PeekPath.keyhole)
            fill(colors.glow, PeekPath.keyhole).opacity(mood == .open ? 1 : (mood == .almost ? 0.4 : 0))
            inside.clipShape(PeekShape(draw: PeekPath.keyhole))
            fill(colors.visitor, PeekPath.hands).opacity((mood == .started || mood == .almost) && !ducks ? 1 : 0)
            bolt
            clothes
            line(colors.snore, 3.5, PeekPath.snore).opacity(mood == .asleep ? 1 : 0)
        }
        .frame(width: PeekPath.width * unit, height: PeekPath.height * unit)
        .compositingGroup()
    }

    private var hoop: some View {
        let open = mood == .open
        return ZStack {
            line(colors.body, PeekPath.hoopWidth, cap: .butt, PeekPath.hoop)
            line(colors.dark.withAlphaComponent(0.14), PeekPath.hoopWidth, cap: .butt, PeekPath.hoop)
        }
        .rotationEffect(.degrees(open ? -32 : 0), anchor: anchor(52, 72))
        .offset(x: open ? -6 * unit : 0, y: open ? -4 * unit : 0)
    }

    private var visitorOutside: some View {
        ZStack {
            line(colors.visitor, 8, PeekPath.raisedArms)
            PeekVisitor(unit: unit, x: 88, y: 48, radius: 24, eyeLine: 46, eye: 4.6, face: .cheering, blinks: blinks, colors: colors)
        }
        .offset(y: mood == .open && !ducks ? 0 : 64 * unit)
    }

    private var inside: some View {
        ZStack {
            PeekVisitor(unit: unit, x: 80, y: 112, radius: 23, eyeLine: 110, eye: 4.2, face: .smiling, blinks: blinks, colors: colors)
                .offset(y: mood == .almost && !ducks ? 0 : 90 * unit)
            PeekVisitor(unit: unit, x: 80, y: 128, radius: 23, eyeLine: 126, eye: 4, face: .sleeping, blinks: false, colors: colors)
                .offset(y: mood == .asleep ? 0 : 90 * unit)
            eyesInTheDark
                .offset(y: ducks ? 70 * unit : 0)
                .opacity(mood.isInTheDark ? 1 : 0)
        }
    }

    private var eyesInTheDark: some View {
        let eyes = PeekEyes(mood: mood, looksAway: looksAway)
        return ZStack {
            ForEach(PeekEyes.places, id: \.self) { x in
                fill(colors.visitor) { PeekPath.dot(x, eyes.y, eyes.radius, &$0) }
                fill(colors.dark) { PeekPath.dot(x + eyes.look.width, eyes.y + eyes.look.height, eyes.pupil, &$0) }
            }
            fill(colors.dark, PeekPath.frown).opacity(mood == .strict ? 1 : 0)
        }
        .scaleEffect(y: blinks ? 0.1 : 1, anchor: anchor(80, eyes.y))
    }

    private var bolt: some View {
        ZStack {
            line(colors.body, 10, PeekPath.bolt)
            line(colors.dark.withAlphaComponent(0.4), 10, PeekPath.bolt)
            fill(colors.shine) {
                PeekPath.dot(30, 139, 5, &$0)
                PeekPath.dot(130, 139, 5, &$0)
            }
        }
        .opacity(mood == .strict ? 1 : 0)
    }

    private var clothes: some View {
        let onHead = mood == .open
        return ZStack {
            ZStack {
                fill(colors.scarf, PeekPath.scarf)
                fill(colors.shine, PeekPath.scarfStripes)
            }
            .opacity(wear == .scarf ? 1 : 0)
            ZStack {
                fill(colors.beanie, PeekPath.beanie)
                fill(colors.shine, PeekPath.beanieTrim)
            }
            .opacity(wear == .beanie ? 1 : 0)
            .offset(x: onHead ? 8 * unit : 0, y: onHead ? 11 * unit : 0)
            ZStack {
                fill(colors.crown, PeekPath.crown)
                fill(colors.dark, PeekPath.crownStones)
            }
            .opacity(wear == .crown ? 1 : 0)
            .offset(x: onHead ? 8 * unit : 0, y: onHead ? 9 * unit : 0)
            ZStack {
                fill(colors.hat, PeekPath.hat)
                line(colors.dark.withAlphaComponent(0.25), 2.6, PeekPath.hatFold)
                line(colors.hatEdge, 3.2, PeekPath.hatTrim)
                fill(colors.shine, PeekPath.hatTrim)
            }
            .opacity(wear == .hat ? 1 : 0)
            .offset(x: onHead ? 8 * unit : 0, y: onHead ? 11 * unit : 0)
        }
        .offset(y: wear != .scarf && onHead && ducks ? 30 * unit : 0)
    }
}

struct PeekBow: View {
    let size: CGFloat
    let colors: PeekColors

    private var unit: CGFloat { PeekPath.unit(size: size) }

    private func line(_ width: CGFloat, _ draw: @escaping @Sendable (inout Path) -> Void) -> some View {
        PeekShape(draw: draw).stroke(Color(uiColor: colors.glow), style: StrokeStyle(lineWidth: width * unit, lineCap: .round, lineJoin: .round))
    }

    var body: some View {
        ZStack {
            line(7, PeekPath.bowTails)
            PeekShape(draw: PeekPath.bowLoops).fill(Color(uiColor: colors.visitor))
            line(2.6, PeekPath.bowFolds)
            PeekShape { PeekPath.dot(80, 21, 7, &$0) }.fill(Color(uiColor: colors.glow))
        }
        .frame(width: PeekPath.width * unit, height: PeekPath.height * unit)
        .compositingGroup()
    }
}

struct PeekEyes {
    static let places: [CGFloat] = [69, 91]

    let y: CGFloat
    let radius: CGFloat
    let pupil: CGFloat
    let look: CGSize

    init(mood: LockMood, looksAway: Bool = false) {
        switch mood {
        case .started: (y, radius, pupil, look) = (105, 10, 5, CGSize(width: 0, height: -3))
        case .strict: (y, radius, pupil, look) = (109, 8, 3.5, CGSize(width: 0, height: 1))
        default: (y, radius, pupil, look) = (108, 7, 3.5, CGSize(width: looksAway ? -2.5 : 2.5, height: 1))
        }
    }
}

private struct PeekVisitor: View {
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
    let colors: PeekColors

    private func fill(_ color: UIColor, _ draw: @escaping @Sendable (inout Path) -> Void) -> some View {
        PeekShape(draw: draw).fill(Color(uiColor: color))
    }

    private func line(_ color: UIColor, _ width: CGFloat, _ draw: @escaping @Sendable (inout Path) -> Void) -> some View {
        PeekShape(draw: draw).stroke(Color(uiColor: color), style: StrokeStyle(lineWidth: width * unit, lineCap: .round))
    }

    var body: some View {
        ZStack {
            line(colors.visitor, 5) { [x, y, radius] in PeekPath.tuft(x, y - radius, &$0) }
            fill(colors.visitor) { [x, y, radius] in PeekPath.visitor(x, y, radius, &$0) }
            if face != .sleeping {
                fill(colors.glow) { [x, eyeLine] in
                    PeekPath.dot(x - 16, eyeLine + 7, 3, &$0)
                    PeekPath.dot(x + 16, eyeLine + 7, 3, &$0)
                }
            }
            eyes
            mouth
        }
    }

    @ViewBuilder private var eyes: some View {
        if face == .sleeping {
            line(colors.dark, 3.5) { [x, eyeLine] in PeekPath.closedEyes(x, eyeLine, &$0) }
        } else {
            ZStack {
                fill(colors.dark) { [x, eyeLine, eye] in
                    PeekPath.dot(x - 9.5, eyeLine, eye, &$0)
                    PeekPath.dot(x + 9.5, eyeLine, eye, &$0)
                }
                fill(colors.shine) { [x, eyeLine] in
                    PeekPath.dot(x - 8, eyeLine - 1.5, 1.4, &$0)
                    PeekPath.dot(x + 11, eyeLine - 1.5, 1.4, &$0)
                }
            }
            .scaleEffect(y: blinks ? 0.1 : 1, anchor: UnitPoint(x: x / PeekPath.width, y: eyeLine / PeekPath.height))
        }
    }

    @ViewBuilder private var mouth: some View {
        switch face {
        case .smiling: line(colors.dark, 3) { [x, eyeLine] in PeekPath.smile(x, eyeLine, &$0) }
        case .cheering: fill(colors.dark) { [x, eyeLine] in PeekPath.cheer(x, eyeLine, &$0) }
        case .sleeping: fill(colors.dark) { [x, eyeLine] in PeekPath.dot(x, eyeLine + 9, 2.5, &$0) }
        }
    }
}

private struct PeekShape: Shape {
    let draw: @Sendable (inout Path) -> Void

    func path(in rect: CGRect) -> Path {
        var path = Path()
        draw(&path)
        let scale = rect.width / PeekPath.width
        return path.applying(CGAffineTransform(a: scale, b: 0, c: 0, d: scale, tx: rect.minX, ty: rect.minY))
    }
}

enum PeekPicture {
    static let headroom: CGFloat = 20

    static func image(mood: LockMood, wear: LockWear, colors: PeekColors, height: CGFloat, scale: CGFloat = 3) -> UIImage {
        let unit = height / (PeekPath.height + headroom)
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = false
        let size = CGSize(width: PeekPath.width * unit, height: height)
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let canvas = context.cgContext
            canvas.scaleBy(x: unit, y: unit)
            canvas.translateBy(x: 0, y: headroom)
            canvas.setLineCap(.butt)
            canvas.setLineJoin(.round)
            line(canvas, colors.body, PeekPath.hoopWidth, PeekPath.hoop)
            line(canvas, colors.dark.withAlphaComponent(0.14), PeekPath.hoopWidth, PeekPath.hoop)
            canvas.setLineCap(.round)
            fill(canvas, colors.body, PeekPath.body)
            fill(canvas, colors.dark, PeekPath.keyhole)
            canvas.saveGState()
            canvas.addPath(path(PeekPath.keyhole))
            canvas.clip()
            if mood == .almost { face(canvas, colors) } else { eyes(canvas, PeekEyes(mood: mood), mood == .strict, colors) }
            canvas.restoreGState()
            if mood == .started || mood == .almost { fill(canvas, colors.visitor, PeekPath.hands) }
            if mood == .strict {
                line(canvas, colors.body, 10, PeekPath.bolt)
                line(canvas, colors.dark.withAlphaComponent(0.4), 10, PeekPath.bolt)
                fill(canvas, colors.shine) {
                    PeekPath.dot(30, 139, 5, &$0)
                    PeekPath.dot(130, 139, 5, &$0)
                }
            }
            clothes(canvas, wear, colors)
        }
    }

    private static func face(_ canvas: CGContext, _ colors: PeekColors) {
        fill(canvas, colors.glow.withAlphaComponent(0.4), PeekPath.keyhole)
        line(canvas, colors.visitor, 5) { PeekPath.tuft(80, 89, &$0) }
        fill(canvas, colors.visitor) { PeekPath.visitor(80, 112, 23, &$0) }
        for side in [-1, 1] as [CGFloat] {
            fill(canvas, colors.glow) { PeekPath.dot(80 + side * 16, 117, 3, &$0) }
            fill(canvas, colors.dark) { PeekPath.dot(80 + side * 9.5, 110, 4.2, &$0) }
            fill(canvas, colors.shine) { PeekPath.dot(81.5 + side * 9.5, 108.5, 1.4, &$0) }
        }
        line(canvas, colors.dark, 3) { PeekPath.smile(80, 110, &$0) }
    }

    private static func eyes(_ canvas: CGContext, _ eyes: PeekEyes, _ frowns: Bool, _ colors: PeekColors) {
        for x in PeekEyes.places {
            fill(canvas, colors.visitor) { PeekPath.dot(x, eyes.y, eyes.radius, &$0) }
            fill(canvas, colors.dark) { PeekPath.dot(x + eyes.look.width, eyes.y + eyes.look.height, eyes.pupil, &$0) }
        }
        if frowns { fill(canvas, colors.dark, PeekPath.frown) }
    }

    private static func clothes(_ canvas: CGContext, _ wear: LockWear, _ colors: PeekColors) {
        switch wear {
        case .nothing: return
        case .scarf:
            fill(canvas, colors.scarf, PeekPath.scarf)
            fill(canvas, colors.shine, PeekPath.scarfStripes)
        case .beanie:
            fill(canvas, colors.beanie, PeekPath.beanie)
            fill(canvas, colors.shine, PeekPath.beanieTrim)
        case .crown:
            fill(canvas, colors.crown, PeekPath.crown)
            fill(canvas, colors.dark, PeekPath.crownStones)
        case .hat:
            fill(canvas, colors.hat, PeekPath.hat)
            line(canvas, colors.dark.withAlphaComponent(0.25), 2.6, PeekPath.hatFold)
            line(canvas, colors.hatEdge, 3.2, PeekPath.hatTrim)
            fill(canvas, colors.shine, PeekPath.hatTrim)
        }
    }

    private static func path(_ draw: (inout Path) -> Void) -> CGPath {
        var path = Path()
        draw(&path)
        return path.cgPath
    }

    private static func fill(_ canvas: CGContext, _ color: UIColor, _ draw: (inout Path) -> Void) {
        canvas.setFillColor(color.cgColor)
        canvas.addPath(path(draw))
        canvas.fillPath()
    }

    private static func line(_ canvas: CGContext, _ color: UIColor, _ width: CGFloat, _ draw: (inout Path) -> Void) {
        canvas.setStrokeColor(color.cgColor)
        canvas.setLineWidth(width)
        canvas.addPath(path(draw))
        canvas.strokePath()
    }
}
