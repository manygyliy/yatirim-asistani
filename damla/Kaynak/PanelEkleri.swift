import SwiftUI

struct IconButton: View {
    let symbol: String
    let label: String
    var ink: Color = Palette.pearl
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(ink)
                .frame(width: 30, height: 30)
                .background(Circle().fill(ink.opacity(0.14)))
        }
        .buttonStyle(PressStyle())
        .help(label)
        .accessibilityLabel(label)
    }
}

struct Chip: View {
    let title: String
    let selected: Bool
    var height: CGFloat = 38
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title).fontWeight(.medium).lineLimit(1).minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.veil(selected ? 0.24 : 0.08)))
        }
        .buttonStyle(PressStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: Renk

struct ColorTab: View {
    @ObservedObject var colors: ColorStore
    let pick: (ColorStore.Slot) -> Void

    private var ratio: Double { colors.front.contrast(with: colors.back) }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 0) {
                swatch(.front, title: "Ön renk")
                swatch(.back, title: "Arka plan")
            }
            .frame(height: 142)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Palette.veil(0.18)))
            .overlay(alignment: .top) {
                Button { withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) { colors.swap() } } label: {
                    Image(systemName: "arrow.left.arrow.right")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Palette.panelTop))
                        .overlay(Circle().strokeBorder(Palette.veil(0.25)))
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel("Renkleri değiştir")
                .padding(.top, 12)
            }
            HStack(spacing: 6) {
                ForEach(ColorFormat.allCases, id: \.self) { format in
                    Chip(title: format.rawValue, selected: colors.format == format, height: 32) { colors.format = format }
                }
            }
            contrast
            history
        }
        .padding(.top, 10)
        .animation(.easeInOut(duration: 0.3), value: colors.front)
        .animation(.easeInOut(duration: 0.3), value: colors.back)
    }

    private func swatch(_ slot: ColorStore.Slot, title: String) -> some View {
        let value = colors.value(slot)
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 8) {
                IconButton(symbol: "eyedropper", label: "Ekrandan seç", ink: value.ink) { pick(slot) }
                IconButton(symbol: colors.copied == slot ? "checkmark" : "doc.on.doc", label: "Kopyala", ink: value.ink) { colors.copy(slot) }
            }
            Spacer()
            Text(title).font(.system(size: 13))
            Text(colors.format.text(value))
                .font(.system(size: 15, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.6)
                .textSelection(.enabled)
        }
        .foregroundStyle(value.ink)
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(value.color)
    }

    private var contrast: some View {
        HStack(spacing: 9) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Kontrast").font(.system(size: 13)).foregroundStyle(Palette.muted)
                Text(String(format: "%.2f", ratio).replacingOccurrences(of: ".", with: ","))
                    .font(.system(size: 22, weight: .semibold, design: .rounded)).monospacedDigit()
            }
            Spacer(minLength: 0)
            grade("AA büyük", passes: ratio >= 3)
            grade("AA", passes: ratio >= 4.5)
            grade("AAA", passes: ratio >= 7)
        }
        .padding(.horizontal, 6)
        .frame(height: 48)
    }

    private func grade(_ name: String, passes: Bool) -> some View {
        HStack(spacing: 4) {
            Image(systemName: passes ? "checkmark.circle.fill" : "xmark.circle")
            Text(name).fontWeight(.medium).lineLimit(1)
        }
        .font(.system(size: 12))
        .fixedSize()
        .foregroundStyle(passes ? Palette.pearl : Palette.muted)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name + (passes ? " uygun" : " uygun değil"))
    }

    @ViewBuilder private var history: some View {
        if colors.history.isEmpty {
            Text("Seçtiğin renkler burada birikir.").foregroundStyle(Palette.muted).frame(height: 32)
        } else {
            HStack(spacing: 8) {
                ForEach(colors.history, id: \.self) { rgb in
                    Button { colors.use(rgb) } label: {
                        Circle().fill(rgb.color).overlay(Circle().strokeBorder(Palette.veil(0.3))).frame(width: 24, height: 24)
                    }
                    .buttonStyle(PressStyle())
                    .help(colors.format.text(rgb))
                    .accessibilityLabel(rgb.hex)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 6)
            .frame(height: 32)
        }
    }
}

// MARK: Süre

struct TimerControls: View {
    @ObservedObject var countdown: Countdown
    private let presets = [5, 10, 25, 60]

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                ForEach(presets, id: \.self) { value in
                    Chip(title: "\(value) dk", selected: countdown.minutes == value) { countdown.setMinutes(value) }
                }
            }
            HStack {
                IconButton(symbol: "minus", label: "Bir dakika azalt") { countdown.setMinutes(countdown.minutes - 1) }
                Text("\(countdown.minutes) dakika").fontWeight(.medium).monospacedDigit().frame(width: 110)
                IconButton(symbol: "plus", label: "Bir dakika artır") { countdown.setMinutes(countdown.minutes + 1) }
            }
            Spacer(minLength: 0)
        }
        .disabled(countdown.isRunning)
        .opacity(countdown.isRunning ? 0.45 : 1)
        .safeAreaInset(edge: .bottom) {
            PrimaryButton(title: countdown.isRunning ? "Durdur" : "Başlat") { countdown.toggle() }
        }
        .padding(.top, 14)
    }
}

// MARK: Durum

/// Durum ekranında pil sağlığı, şarj döngüsü ve Apple'ın pil durumu.
struct WearCards: View {
    let wear: BatteryWear

    var body: some View {
        HStack(spacing: 8) {
            if let health = wear.health {
                tile("Sağlık", symbol: "heart", value: "%\(health)", warn: health < 80,
                     help: "Pil sağlığı: fabrika kapasitesinin %\(health)'i")
            }
            if let cycles = wear.cycleText {
                tile("Döngü", symbol: "arrow.triangle.2.circlepath", value: cycles, warn: (wear.cycles ?? 0) >= wear.cycleLimit,
                     help: "Şarj döngüsü: \(wear.cycles ?? 0) / \(wear.cycleLimit)")
            }
            if let condition = wear.condition {
                tile("Durum", symbol: "checkmark.seal", value: condition.text, warn: condition != .normal, help: condition.fullText)
            }
        }
        .padding(.top, 10)
    }

    private func tile(_ title: String, symbol: String, value: String, warn: Bool, help: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Image(systemName: symbol).font(.system(size: 11))
                Text(title).font(.system(size: 12))
            }
            .foregroundStyle(Palette.muted)
            .lineLimit(1)
            Text(value)
                .font(.system(size: 15, weight: .semibold, design: .rounded)).monospacedDigit()
                .foregroundStyle(warn ? (Palette.hot.first ?? Palette.pearl) : Palette.pearl)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Palette.veil(0.08)))
        .help(help)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(help)
    }
}

struct SpeedCards: View {
    let speed: NetworkSpeed
    var titles = ("İndirme", "Yükleme")
    var compact = false

    var body: some View {
        HStack(spacing: 10) {
            card(titles.0, symbol: "arrow.down", value: speed.down)
            card(titles.1, symbol: "arrow.up", value: speed.up)
        }
        .padding(.top, compact ? 10 : 14)
    }

    private func card(_ title: String, symbol: String, value: Double) -> some View {
        VStack(alignment: .leading, spacing: compact ? 1 : 4) {
            Label(title, systemImage: symbol).font(.system(size: 13)).foregroundStyle(Palette.muted)
            Text(speedText(value))
                .font(.system(size: compact ? 15 : 17, weight: .semibold, design: .rounded)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, compact ? 8 : 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Palette.veil(0.08)))
    }
}
