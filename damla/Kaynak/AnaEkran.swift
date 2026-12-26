import SwiftUI

/// Sekmelerin kullandığı veriler.
struct Stores {
    let colors: ColorStore
    let music: MusicStore
    let shelf: ShelfStore
    let uninstall: UninstallStore
}

struct HomeTab: View {
    @ObservedObject var model: DamlaModel
    @ObservedObject var countdown: Countdown
    @ObservedObject var colors: ColorStore
    @ObservedObject var music: MusicStore
    @ObservedObject var shelf: ShelfStore
    @ObservedObject var uninstall: UninstallStore

    private var editing: Bool {
        get { model.editingHome }
        nonmutating set { model.editingHome = newValue }
    }

    @State private var showsCredit = false
    @State private var creditTurn = 0

    init(model: DamlaModel, stores: Stores) {
        self.model = model
        self.countdown = model.countdown
        self.colors = stores.colors
        self.music = stores.music
        self.shelf = stores.shelf
        self.uninstall = stores.uninstall
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                title
                Spacer()
                Button(editing ? "Bitti" : "Düzenle") { withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { editing.toggle() } }
                    .buttonStyle(PressStyle())
                    .foregroundStyle(Palette.rose)
            }
            .padding(.horizontal, 6)
            .frame(height: 28)
            if editing { themeCard } else { memoryCard }
            if !model.favorites.isEmpty {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 2), spacing: 8) {
                    ForEach(model.favorites, id: \.self) { tab in tile(tab) }
                }
            }
        }
    }

    /// "Damla"ya dokununca birkaç saniye yapımcının adı görünür.
    private var title: some View {
        Button {
            guard !editing else { return }
            withAnimation(.easeOut(duration: 0.25)) { showsCredit.toggle() }
            guard showsCredit else { return }
            creditTurn += 1
            let turn = creditTurn
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
                if turn == creditTurn { withAnimation(.easeOut(duration: 0.25)) { showsCredit = false } }
            }
        } label: {
            ZStack(alignment: .leading) {
                if showsCredit && !editing {
                    Text("Powered by Feridun Akgüngör").font(.system(size: 13, weight: .medium)).foregroundStyle(Palette.rose)
                        .lineLimit(1)
                        .transition(AnyTransition.opacity)
                } else {
                    Text(editing ? "Düzenle" : "Damla").font(.system(size: 17, weight: .semibold))
                        .transition(AnyTransition.opacity)
                }
            }
            .frame(height: 28)
        }
        .buttonStyle(PressStyle())
    }

    private var themeCard: some View {
        let chosen = ThemeStore.shared.theme
        return VStack(alignment: .leading, spacing: 10) {
            Text("Tema: " + chosen.hexes.name).font(.system(size: 14, weight: .semibold))
            HStack(spacing: 0) {
                ForEach(Theme.allCases, id: \.self) { theme in
                    Button { withAnimation(.easeInOut(duration: 0.35)) { ThemeStore.shared.choose(theme) } } label: {
                        swatch(theme, chosen: theme == chosen).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PressStyle())
                    .help(theme.hexes.name)
                    .accessibilityLabel(theme.hexes.name)
                    .accessibilityAddTraits(theme == chosen ? .isSelected : [])
                }
            }
            Text("Altta en çok 4 özellik büyütebilirsin.").font(.system(size: 12)).foregroundStyle(Palette.muted)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: 124)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Palette.veil(0.09)))
    }

    /// Temanın küçük küresi: üstü zemin, altı sıvı rengi.
    private func swatch(_ theme: Theme, chosen: Bool) -> some View {
        let colors = ThemeColors(theme)
        return Circle()
            .fill(LinearGradient(stops: [.init(color: colors.panelTop, location: 0), .init(color: colors.panelTop, location: 0.5),
                                         .init(color: colors.cool[0], location: 0.5), .init(color: colors.cool[1], location: 1)],
                                 startPoint: .top, endPoint: .bottom))
            .overlay(Circle().strokeBorder(colors.accent.opacity(0.8), lineWidth: 1.5))
            .frame(width: 28, height: 28)
            .padding(3)
            .overlay(Circle().strokeBorder(Palette.pearl, lineWidth: 2).opacity(chosen ? 1 : 0))
    }

    /// Belleği gösterir ve tek dokunuşla rahatlatır. Küreye dokununca ayrıntı açılır.
    private var memoryCard: some View {
        HStack(spacing: 14) {
            Button { model.tab = .memory } label: {
                Orb(percent: model.memory.percent, colors: model.memory.strained ? Palette.hot : Palette.cool, fast: model.isBusy,
                    bubbling: model.isBusy, showsSky: false, awake: false, size: 96)
            }
            .buttonStyle(PressStyle())
            .help("Bellek ayrıntıları")
            VStack(alignment: .leading, spacing: 2) {
                Text(model.memoryTitle).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                Text(model.memoryDetail).font(.system(size: 12)).foregroundStyle(Palette.muted).lineLimit(2).minimumScaleFactor(0.85)
                PrimaryButton(title: model.sweeping ? "Rahatlatılıyor" : "Rahatlat", enabled: !model.isBusy, height: 32) { model.sweep() }
                    .padding(.top, 6)
            }
        }
        .padding(12)
        .frame(height: 124)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Palette.veil(0.09)))
    }

    private func tap(_ tab: DamlaTab) {
        if editing {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) { model.toggleFavorite(tab) }
        } else {
            model.tab = tab
        }
    }

    private func tile(_ tab: DamlaTab) -> some View {
        Button { tap(tab) } label: {
            HStack(spacing: 9) {
                Image(systemName: tab.symbol).font(.system(size: 16)).foregroundStyle(Palette.rose).frame(width: 22)
                VStack(alignment: .leading, spacing: 1) {
                    Text(value(tab)).font(.system(size: 14, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.75)
                    Text(tab.name).font(.system(size: 12)).foregroundStyle(Palette.muted)
                }
                Spacer(minLength: 0)
                if editing { Image(systemName: "minus.circle.fill").foregroundStyle(Palette.pearl) }
            }
            .padding(.horizontal, 11)
            .frame(maxWidth: .infinity)
            .frame(height: 62)
            .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(Palette.veil(0.09)))
        }
        .buttonStyle(PressStyle())
    }

    private func value(_ tab: DamlaTab) -> String {
        switch tab {
        case .home: return ""
        case .memory: return "%\(model.memory.percent)"
        case .cpu: return "%\(model.cpu)"
        case .disk: return model.disks.first.map { diskText($0.free) + " boş" } ?? "Okunuyor"
        case .status: return model.battery.map { "%\($0.percent)" } ?? speedText(model.network.down)
        case .awake: return model.isAwake ? "Açık" : "Kapalı"
        case .timer: return clockText(countdown.remaining(now: model.now))
        case .color: return colors.format.text(colors.front)
        case .clips: return model.clips.isEmpty ? "Boş" : "\(model.clips.count) metin"
        case .music: return music.track?.title ?? "Çalmıyor"
        case .shelf: return shelf.files.isEmpty ? "Boş" : "\(shelf.files.count) dosya"
        case .uninstall: return uninstall.appCount > 0 ? "\(uninstall.appCount) uygulama" : "Sürükle bırak"
        }
    }
}

// MARK: Müzik

struct MusicTab: View {
    @ObservedObject var music: MusicStore

    private var playing: Bool { music.track?.playing ?? false }

    var body: some View {
        VStack(spacing: 2) {
            Orb(percent: playing ? 62 : 34, label: " ", colors: playing ? Palette.hot : Palette.cool, fast: playing,
                bubbling: playing, showsSky: false, awake: false, size: 120)
                .overlay(Image(systemName: "music.note").font(.system(size: 42, weight: .medium))
                    .foregroundStyle(Palette.orbInk(level: playing ? 62 : 34))
                    .shadow(color: Palette.orbShade(level: playing ? 62 : 34).opacity(0.6), radius: 6))
                .accessibilityHidden(true)
                .padding(.top, 6)
                .padding(.bottom, 8)
            Text(title).font(.system(size: 17, weight: .semibold)).lineLimit(1)
            Text(detail).foregroundStyle(Palette.muted).lineLimit(2).multilineTextAlignment(.center)
            Spacer(minLength: 0)
            if music.track == nil {
                HStack(spacing: 8) {
                    ForEach(MusicStore.Player.allCases.filter { $0.url != nil }, id: \.self) { player in
                        PrimaryButton(title: player.name, quiet: true) { music.open(player) }
                    }
                    PrimaryButton(title: "YouTube", quiet: true) { music.openYouTube() }
                }
            } else {
                HStack(spacing: 18) {
                    control("backward.fill", "Önceki şarkı", size: 42) { music.send(.previous) }
                    control(playing ? "pause.fill" : "play.fill", playing ? "Duraklat" : "Çal", size: 54) { music.send(.toggle) }
                    control("forward.fill", "Sonraki şarkı", size: 42) { music.send(.next) }
                }
            }
        }
        .onAppear { music.enable() }
    }

    private var title: String {
        if music.needsPermission { return "İzin gerekiyor" }
        return music.track?.title ?? "Çalan bir şey yok"
    }

    private var detail: String {
        if music.needsPermission { return "Sistem Ayarları > Gizlilik ve Güvenlik > Otomasyon bölümünde Damla'ya izin ver." }
        guard let track = music.track else { return "Birini aç ve bir şarkı başlat" }
        return [track.artist, track.source].filter { !$0.isEmpty }.joined(separator: ", ")
    }

    private func control(_ symbol: String, _ label: String, size: CGFloat, action: @escaping () -> Void) -> some View {
        let main = size > 50
        return Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size * 0.36, weight: .semibold))
                .contentTransition(.symbolEffect(.replace))
                .foregroundStyle(main ? Palette.wine : Palette.pearl)
                .frame(width: size, height: size)
                .background(Circle().fill(main ? Palette.pearl : Palette.veil(0.12)))
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(label)
    }
}
