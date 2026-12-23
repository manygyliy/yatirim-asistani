import SwiftUI

/// Bir temanın hazır renkleri.
struct ThemeColors {
    let panelTop, panelBottom, well, ink, onInk, muted, accent: Color
    let cool, warm, hot, drop: [Color]

    init(_ theme: Theme) {
        func color(_ hex: String) -> Color { (RGB(hex: hex) ?? RGB(red: 0, green: 0, blue: 0)).color }
        let hexes = theme.hexes
        panelTop = color(hexes.top)
        panelBottom = color(hexes.bottom)
        well = color(hexes.well)
        ink = color(hexes.ink)
        onInk = color(hexes.onInk)
        muted = color(hexes.muted)
        accent = color(hexes.accent)
        cool = hexes.cool.map(color)
        warm = hexes.warm.map(color)
        hot = hexes.hot.map(color)
        drop = hexes.drop.map(color)
    }
}

/// Seçili tema; bu Mac'te saklanır.
final class ThemeStore: ObservableObject {
    static let shared = ThemeStore()

    @Published private(set) var theme: Theme
    private(set) var colors: ThemeColors

    private init() {
        let saved = UserDefaults.standard.string(forKey: "tema").flatMap(Theme.init(rawValue:)) ?? .wine
        theme = saved
        colors = ThemeColors(saved)
    }

    func choose(_ new: Theme) {
        guard new != theme else { return }
        colors = ThemeColors(new)
        theme = new
        UserDefaults.standard.set(new.rawValue, forKey: "tema")
    }
}

/// Seçili temanın renkleri.
enum Palette {
    private static var colors: ThemeColors { ThemeStore.shared.colors }
    private static var isLight: Bool { ThemeStore.shared.theme.isLight }

    static var panelTop: Color { colors.panelTop }
    static var panelBottom: Color { colors.panelBottom }
    static var well: Color { colors.well }
    static var pearl: Color { colors.ink }
    static var wine: Color { colors.onInk }
    static var muted: Color { colors.muted }
    static var rose: Color { colors.accent }
    static var hot: [Color] { colors.hot }
    static var warm: [Color] { colors.warm }
    static var cool: [Color] { colors.cool }
    static var drop: [Color] { colors.drop }

    /// Kart ve çizgi rengi: koyu temada beyaz, açık temada mürekkep.
    static func veil(_ opacity: Double) -> Color { isLight ? colors.ink.opacity(opacity * 0.75) : .white.opacity(opacity) }
    /// Kürenin üstündeki yazı. Açık temada küre boşken koyu olur.
    static func orbInk(level: Int) -> Color { isLight ? (level >= 55 ? .white : colors.ink) : colors.ink }
    static func orbShade(level: Int) -> Color { isLight ? (level >= 55 ? colors.ink.opacity(0.6) : .clear) : colors.well }
}

/// Yüzeyi dalgalı sıvı. `level` 0-1 arasıdır ve yumuşak geçiş yapar.
struct Wave: Shape {
    var level: Double
    var phase: Double
    var height: Double

    var animatableData: Double {
        get { level }
        set { level = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let surface = rect.maxY - rect.height * CGFloat(min(1, max(0, level)))
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        var x = rect.minX
        while x <= rect.maxX + 2 {
            let angle = Double((x - rect.minX) / rect.width) * 2 * .pi + phase
            path.addLine(to: CGPoint(x: x, y: surface + CGFloat(sin(angle) * height)))
            x += 2
        }
        path.addLine(to: CGPoint(x: rect.maxX + 2, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// Cam küre: bellek, işlemci ve diskte sıvı; Uyanık sekmesinde ay ve güneş.
struct Orb: View {
    let percent: Int
    /// Yüzde yerine gösterilecek yazı (geri sayım).
    var label: String?
    let colors: [Color]
    let fast: Bool
    let bubbling: Bool
    let showsSky: Bool
    let awake: Bool
    var size: CGFloat = 148
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Küre yalnızca panel açılırken boş başlayıp dolar; ekran değişince hemen dolu gelir.
    static var introEnds = Date.distantPast
    @State private var filled = Date() > Orb.introEnds

    private var shown: Int { filled || reduceMotion ? percent : 0 }

    var body: some View {
        ZStack {
            Circle().fill(Palette.well)
            liquid.opacity(showsSky ? 0 : 1)
            sky.opacity(showsSky ? 1 : 0)
            Circle().fill(RadialGradient(colors: [.clear, .white.opacity(0.24)], center: UnitPoint(x: 0.5, y: 0.4),
                                         startRadius: 66, endRadius: 124))
            Circle().strokeBorder(LinearGradient(colors: [.white, Palette.rose.opacity(0.7)], startPoint: .top, endPoint: .bottom),
                                  lineWidth: 2.5)
            Circle().trim(from: 0.55, to: 0.69)
                .stroke(.white.opacity(0.75), style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .padding(20)
            Text(label ?? "%\(shown)")
                .font(.system(size: label == nil ? 52 : (label?.count ?? 0) > 5 ? 38 : 48, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText(value: Double(shown)))
                .animation(reduceMotion ? nil : .easeOut(duration: 0.8), value: shown)
                .foregroundStyle(Palette.orbInk(level: shown))
                .shadow(color: Palette.orbShade(level: shown).opacity(0.75), radius: 6, y: 1)
                .opacity(showsSky ? 0 : 1)
        }
        .frame(width: 200, height: 200)
        .shadow(color: (showsSky ? Palette.rose : colors[0]).opacity(0.28), radius: 26, y: 8)
        .animation(.easeInOut(duration: 0.45), value: showsSky)
        // 200 noktalık çizim istenen boya küçültülür.
        .scaleEffect(size / 200)
        .frame(width: size, height: size)
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { filled = true }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(showsSky ? (awake ? "Uyanık tutuluyor" : "Uyku açık") : label ?? "Yüzde \(percent)")
    }

    private var liquid: some View {
        TimelineView(.animation(minimumInterval: 1 / 60, paused: reduceMotion || showsSky)) { context in
            let time = reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600)
            let speed = fast ? 3.4 : 1.3
            let level = Double(shown) / 100
            let fill = LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
            ZStack {
                Wave(level: level + 0.02, phase: -time * speed * 0.7, height: 8).fill(fill).opacity(0.45)
                Wave(level: level, phase: time * speed, height: 6).fill(fill)
                if bubbling && !reduceMotion { bubbles(time) }
            }
            .animation(reduceMotion ? nil : .spring(response: 1.3, dampingFraction: 0.62), value: shown)
            .animation(.easeInOut(duration: 1.2), value: colors)
        }
        .clipShape(Circle().inset(by: 3))
    }

    private func bubbles(_ time: Double) -> some View {
        ForEach(0..<7, id: \.self) { index in
            let progress = (time * 0.8 + Double(index) * 0.29).truncatingRemainder(dividingBy: 1)
            Circle().fill(.white.opacity(0.85 * sin(progress * .pi)))
                .frame(width: CGFloat(5 + (index * 3) % 7))
                .offset(x: CGFloat((index * 37) % 100 - 50), y: CGFloat(70 - progress * 130))
        }
    }

    private var sky: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [Color(red: 1, green: 0.953, blue: 0.839), Color(red: 1, green: 0.604, blue: 0.384)],
                                     center: UnitPoint(x: 0.4, y: 0.3), startRadius: 0, endRadius: 90))
                .frame(width: 108, height: 108)
            Circle().fill(Palette.well)
                .frame(width: 110, height: 110)
                .offset(x: awake ? 140 : 27, y: awake ? -90 : -17)
        }
        .frame(width: 200, height: 200)
        .clipShape(Circle().inset(by: 3))
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.9), value: awake)
    }
}
