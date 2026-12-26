import SwiftUI

struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.5), value: configuration.isPressed)
    }
}

struct PrimaryButton: View {
    let title: String
    var quiet = false
    var enabled = true
    var height: CGFloat = 40
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(quiet ? Palette.pearl : Palette.wine)
                .lineLimit(1)
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .background(RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(quiet ? Palette.veil(0.12) : Palette.pearl))
        }
        .buttonStyle(PressStyle())
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.55)
    }
}

/// Panelin kapanmasını gerektiren işler; AppDelegate doldurur.
struct PanelActions {
    var close: () -> Void
    var pickColor: (ColorStore.Slot) -> Void
    var grabText: () -> Void
    var chooseFiles: () -> Void
    var airDrop: () -> Void
}

/// Saydam pencerenin içeriği. Kartın dışına tıklamak paneli kapatır.
struct RootView: View {
    static let width: CGFloat = 324
    static let margin: CGFloat = 40

    @ObservedObject var model: DamlaModel
    let stores: Stores
    let actions: PanelActions
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    private var reduceMotion: Bool {
        #if ORNEK_PIL
        // Test Mac'inde hareket azaltma açık; açılış karesi yakalanırken yok sayılır.
        if UserDefaults.standard.bool(forKey: "ornekYavas") { return false }
        #endif
        return systemReduceMotion
    }

    /// Panel kapanış animasyonu bitene kadar durur.
    @ObservedObject var themes = ThemeStore.shared
    @State private var mounted = false
    @State private var progress = 0.0

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.opacity(0.001).onTapGesture(perform: actions.close)
            if mounted {
                ZStack(alignment: .top) {
                    // Tema değişince panel yeni renklerle baştan çizilir ve yumuşakça geçer.
                    PanelView(model: model, stores: stores, actions: actions)
                        .id(themes.theme)
                        .transition(AnyTransition.opacity)
                }
                .modifier(DropReveal(progress: reduceMotion ? 1 : progress, anchor: model.iconAnchor))
                .opacity(reduceMotion ? progress : 1)
                .allowsHitTesting(model.isOpen)
                .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onChange(of: model.isOpen) { _, open in open ? appear() : disappear() }
        .environment(\.colorScheme, themes.theme.isLight ? .light : .dark)
    }

    private func appear() {
        Orb.introEnds = Date().addingTimeInterval(0.4)
        mounted = true
        // Görünüm önce damla olarak yerleşsin, sonra büyüsün.
        DispatchQueue.main.async {
            guard model.isOpen else { return }
            withAnimation(DropReveal.opening) { progress = 1 }
        }
    }

    private func disappear() {
        withAnimation(DropReveal.closing) { progress = 0 }
        DispatchQueue.main.asyncAfter(deadline: .now() + DropReveal.closingTime + 0.02) {
            if !model.isOpen { mounted = false }
        }
    }
}

struct PanelView: View {
    @ObservedObject var model: DamlaModel

    @ObservedObject private var countdown: Countdown
    private let stores: Stores
    private let actions: PanelActions

    init(model: DamlaModel, stores: Stores, actions: PanelActions) {
        self.model = model
        self.countdown = model.countdown
        self.stores = stores
        self.actions = actions
    }

    /// Pili olmayan Mac'te Durum sekmesinde küre yoktur.
    private var hasOrb: Bool { model.tab != .status || model.battery != nil }
    private var hasHeader: Bool {
        switch model.tab {
        case .memory, .cpu, .disk, .status, .awake, .timer: return true
        default: return false
        }
    }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ObservedObject private var login = LoginItem.shared

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                VStack(spacing: 0) {
                    if hasHeader { header }
                    content.frame(maxHeight: .infinity, alignment: .top)
                }
                .id(model.tab)
                .transition(reduceMotion ? AnyTransition.identity : AnyTransition.asymmetric(insertion: slide(entering: true), removal: slide(entering: false)))
            }
            Dock(model: model)
            footer
        }
        .padding(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16))
        .foregroundStyle(Palette.pearl)
        .font(.system(size: 13))
        .frame(width: RootView.width, height: DamlaTab.panelHeight(favorites: model.favorites))
        .background(LinearGradient(colors: [Palette.panelTop, Palette.panelBottom], startPoint: .top, endPoint: .bottom))
        .dropDestination(for: URL.self) { urls, _ in
            let files = urls.filter(\.isFileURL)
            guard !files.isEmpty else { return false }
            // Kaldır ekranındayken bırakılan uygulama kaldırma için açılır.
            if model.tab == .uninstall, let first = files.first {
                stores.uninstall.open(first)
                return true
            }
            stores.shelf.add(files)
            model.tab = .shelf
            return true
        }
        .animation(reduceMotion ? nil : SlidePage.motion, value: model.tab)
    }

    private func slide(entering: Bool) -> AnyTransition {
        AnyTransition.modifier(active: SlidePage(away: 1, entering: entering, model: model),
                               identity: SlidePage(away: 0, entering: entering, model: model))
            .animation(SlidePage.motion)
    }

    private var footer: some View {
        HStack {
            Button { login.toggle() } label: {
                HStack(spacing: 6) {
                    Image(systemName: login.isOn ? "checkmark.circle.fill" : "circle")
                    Text("Mac açılınca başlat")
                }
            }
            .accessibilityAddTraits(login.isOn ? .isSelected : [])
            Spacer()
            Button("Damla'dan çık") { NSApplication.shared.terminate(nil) }
        }
        .buttonStyle(PressStyle())
        .font(.system(size: 12))
        .foregroundStyle(Palette.muted)
        .padding(.horizontal, 6)
        .padding(.top, 10)
        .onAppear { login.refresh() }
    }

    // MARK: Küre ve başlık

    private var header: some View {
        VStack(spacing: 2) {
            if hasOrb { orb }
            Text(title).font(.system(size: 17, weight: .semibold)).padding(.top, hasOrb ? 0 : 12)
            Text(subtitle).foregroundStyle(Palette.muted).lineLimit(1).minimumScaleFactor(0.8)
        }
    }

    private var orb: some View {
        Orb(percent: percent, label: model.tab == .timer ? clockText(countdown.remaining(now: model.now)) : nil,
            colors: liquidColors, fast: model.tab == .cpu || model.isBusy,
            bubbling: (model.isBusy && model.tab == .memory) || (model.tab == .status && model.battery?.charging == true),
            showsSky: model.tab == .awake, awake: model.isAwake, size: 108)
            .padding(.top, 10)
            .padding(.bottom, 8)
    }

    private var percent: Int {
        switch model.tab {
        case .cpu: return model.cpu
        case .disk: return model.disks.first?.percent ?? 0
        case .status: return model.battery?.percent ?? 0
        case .timer: return countdown.percent(now: model.now)
        default: return model.memory.percent
        }
    }

    private var liquidColors: [Color] {
        switch model.tab {
        case .cpu: return model.cpu > 80 ? Palette.hot : Palette.warm
        case .disk: return (model.disks.first?.percent ?? 0) > 90 ? Palette.hot : Palette.cool
        case .status: return model.battery?.low == true ? Palette.hot : Palette.cool
        case .timer: return Palette.hot
        default: return model.memory.strained ? Palette.hot : Palette.cool
        }
    }

    private var title: String {
        switch model.tab {
        case .memory: return model.memoryTitle
        case .cpu: return model.cpu > 80 ? "İşlemci zorlanıyor" : model.cpu > 45 ? "İşlemci çalışıyor" : "İşlemci sakin"
        case .disk: return model.disks.first.map { diskText($0.free) + " boş" } ?? "Disk okunuyor"
        case .awake: return model.isAwake ? "Mac uyanık kalıyor" : "Uyku açık"
        case .status:
            guard let battery = model.battery else { return "İnternet hızı" }
            return battery.low ? "Pil azaldı" : "Pil yeterli"
        case .timer: return countdown.isRunning ? "Geri sayıyor" : countdown.finished ? "Süre doldu" : "Zamanlayıcı"
        default: return ""
        }
    }

    private var subtitle: String {
        switch model.tab {
        case .memory:
            return model.memoryDetail
        case .cpu:
            guard let top = model.busyApps.first else { return "Açık uygulamalar boşta" }
            return "En çok yoran: \(top.name)"
        case .disk:
            return model.disks.first.map { "\(diskText($0.used)) / \(diskText($0.total)) dolu" } ?? " "
        case .awake:
            guard model.isAwake else { return "Mac her zamanki gibi uyur" }
            return model.awakeEnd.map { remainingText($0, now: model.now) } ?? "Sen kapatana kadar"
        case .status: return model.battery?.detail ?? "Bu Mac'te pil yok"
        case .timer: return countdown.isRunning ? "Süre: \(countdown.minutes) dakika" : "Bitince haber verir"
        default: return ""
        }
    }

    // MARK: Sekmeler

    @ViewBuilder private var content: some View {
        switch model.tab {
        case .home: HomeTab(model: model, stores: stores)
        case .music: MusicTab(music: stores.music)
        case .shelf: ShelfTab(shelf: stores.shelf, choose: actions.chooseFiles, airDrop: actions.airDrop)
        case .memory: memoryList
        case .cpu:
            if model.isQuiet { quiet } else { cpuBars }
        case .disk:
            DiskTab(speed: model.diskSpeed, externals: model.disks.filter { $0.id != "/" }, close: actions.close)
        case .status:
            VStack(spacing: 0) {
                SpeedCards(speed: model.network)
                if let wear = model.battery?.wear { WearCards(wear: wear) }
            }
        case .awake: awakeControls
        case .timer: TimerControls(countdown: countdown)
        case .color: ColorTab(colors: stores.colors, pick: actions.pickColor)
        case .clips: clipList
        case .uninstall: UninstallTab(store: stores.uninstall)
        }
    }

    private var relieveTitle: String {
        if model.closing { return "Kapatılıyor" }
        if model.sweeping { return "Rahatlatılıyor" }
        if model.selected.isEmpty { return "Rahatlat" }
        return "Seçilenleri kapat, " + memoryText(model.selectedBytes)
    }

    private var memoryList: some View {
        VStack(spacing: 10) {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(model.appsByMemory) { app in
                        AppRow(app: app, selected: model.selected.contains(app.pid)) { model.toggle(app.pid) }
                            .transition(AnyTransition.opacity)
                    }
                }
                if model.apps.isEmpty { Text("Açık uygulama yok").foregroundStyle(Palette.muted).padding(.top, 12) }
            }
            .scrollIndicators(.hidden)
            PrimaryButton(title: relieveTitle, enabled: !model.isBusy) {
                if model.selected.isEmpty { model.sweep() } else { model.relieve() }
            }
        }
        .padding(.top, 14)
    }

    /// Çubuklar, o anki toplam yükün ne kadarını kimin yaptığını gösterir.
    private var cpuBars: some View {
        let load = max(1, Double(model.cpu))
        let apps = model.busyApps.map { Bar(id: "\($0.pid)", name: $0.name, value: percentText($0.cpu), fraction: $0.cpu / load) }
        let system = Bar(id: "sistem", name: "macOS ve arka plan", value: percentText(model.systemCPU), fraction: model.systemCPU / load)
        return bars(model.systemCPU >= 1 ? apps + [system] : apps)
    }

    private var quiet: some View {
        VStack(spacing: 8) {
            Image(systemName: "leaf").font(.system(size: 28, weight: .light)).foregroundStyle(Palette.rose)
            Text("Ortalık Sakin").font(.system(size: 17, weight: .semibold))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private struct Bar: Identifiable {
        let id: String
        let name: String
        let value: String
        let fraction: Double
    }

    private func bars(_ items: [Bar]) -> some View {
        VStack(spacing: 8) {
            ForEach(items) { item in
                VStack(spacing: 7) {
                    HStack {
                        Text(item.name).fontWeight(.medium).lineLimit(1)
                        Spacer()
                        Text(item.value).monospacedDigit().foregroundStyle(Palette.muted)
                    }
                    GeometryReader { geometry in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Palette.veil(0.13))
                            Capsule().fill(Palette.rose)
                                .frame(width: geometry.size.width * CGFloat(min(1, max(0.01, item.fraction))))
                        }
                    }
                    .frame(height: 6)
                }
            }
        }
        .padding(.top, 14)
        .padding(.horizontal, 6)
    }

    private var awakeControls: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                ForEach(AwakeLength.allCases, id: \.self) { length in
                    Chip(title: length.name, selected: model.awakeLength == length) { model.setAwakeLength(length) }
                }
            }
            Text("Ekran kapanabilir, işlerin sürer.").font(.system(size: 12)).foregroundStyle(Palette.muted).padding(.top, 8)
            Spacer(minLength: 0)
            PrimaryButton(title: model.isAwake ? "Uykuya izin ver" : "Uyanık tut") { model.toggleAwake() }
        }
        .padding(.top, 14)
    }

    private var clipList: some View {
        let shown = matching(model.clips, model.clipQuery)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(Palette.muted)
                TextField("Kopyaladıklarında ara", text: $model.clipQuery).textFieldStyle(.plain)
            }
            .padding(.horizontal, 12)
            .frame(height: 34)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.veil(0.08)))
            if let notice = model.clipNotice {
                Text(notice).foregroundStyle(Palette.rose).padding(.horizontal, 12).fixedSize(horizontal: false, vertical: true)
            }
            if shown.isEmpty {
                Text(model.clips.isEmpty ? "Geçmiş boş. Kopyaladığın metinler burada görünür." : "Eşleşen metin yok.")
                    .foregroundStyle(Palette.muted).padding(.horizontal, 12)
                Spacer(minLength: 0)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(shown) { clip in
                            ClipRow(clip: clip, now: model.now, copied: model.copiedID == clip.id,
                                    pin: { withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { model.togglePin(clip) } },
                                    action: { model.copy(clip) })
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
            HStack(spacing: 8) {
                PrimaryButton(title: "Ekrandan yazı al") { actions.grabText() }
                PrimaryButton(title: "Temizle", quiet: true, enabled: model.clips.contains { !$0.pinned }) {
                    withAnimation(.easeOut(duration: 0.3)) { model.clearClips() }
                }
                .frame(width: 92)
            }
        }
        .padding(.top, 10)
    }
}

/// Altta sabit duran çubuk. Seçim balonu simgeden simgeye akar.
struct Dock: View {
    @ObservedObject var model: DamlaModel
    @Namespace private var space
    private var editing: Bool { model.editingHome && model.tab == .home }

    var body: some View {
        let items = DamlaTab.dock(favorites: model.favorites)
        let selected = items.contains(model.tab) ? model.tab : .home
        let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: DamlaTab.dockColumns(items.count))
        return LazyVGrid(columns: columns, spacing: 0) {
            ForEach(items, id: \.self) { tab in
                DockItem(tab: tab, selected: tab == selected, adding: editing && tab != .home,
                         full: model.favorites.count >= 4, space: space) { tap(tab) }
            }
        }
        .padding(.top, 6)
        .animation(.spring(response: 0.28, dampingFraction: 0.76), value: model.tab)
    }

    private func tap(_ tab: DamlaTab) {
        if editing {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) {
                if tab == .home { model.editingHome = false } else { model.toggleFavorite(tab) }
            }
        } else {
            model.tab = tab
        }
    }
}

private struct DockItem: View {
    let tab: DamlaTab
    let selected: Bool
    /// Düzenlerken dokunmak özelliği ana ekranda büyütür.
    let adding: Bool
    let full: Bool
    let space: Namespace.ID
    let action: () -> Void
    @State private var bounces = 0

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: tab.symbol).font(.system(size: 15)).frame(height: 20)
                    .symbolEffect(.bounce, value: bounces)
                    .foregroundStyle(selected ? Palette.rose : Palette.pearl)
                    .overlay(alignment: .topTrailing) {
                        if adding { Image(systemName: "plus.circle.fill").font(.system(size: 11)).foregroundStyle(Palette.rose).offset(x: 10, y: -5) }
                    }
                Text(tab.name).font(.system(size: 11, weight: .medium)).lineLimit(1).minimumScaleFactor(0.75)
            }
            .padding(.horizontal, 2)
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background {
                if selected {
                    RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Palette.veil(0.14))
                        .matchedGeometryEffect(id: "secim", in: space)
                }
            }
        }
        .buttonStyle(PressStyle())
        .opacity(adding && full ? 0.45 : 1)
        .onChange(of: selected) { _, now in if now { bounces += 1 } }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct AppRow: View {
    let app: AppUsage
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                ZStack {
                    Circle().strokeBorder(Palette.muted.opacity(0.7), lineWidth: 1.5)
                    Circle().fill(Palette.pearl).scaleEffect(selected ? 1 : 0.01)
                    Image(systemName: "checkmark").font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Palette.wine).scaleEffect(selected ? 1 : 0.01)
                }
                .frame(width: 18, height: 18)
                Text(app.name).fontWeight(.medium).lineLimit(1)
                Spacer()
                Text(memoryText(app.bytes)).monospacedDigit().foregroundStyle(Palette.muted)
            }
            .padding(.horizontal, 10)
            .frame(height: 34)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.veil(hovering ? 0.06 : 0)))
        }
        .buttonStyle(PressStyle())
        .onHover { hovering = $0 }
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: selected)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct ClipRow: View {
    let clip: Clip
    let now: Date
    let copied: Bool
    let pin: () -> Void
    let action: () -> Void
    @State private var hovering = false

    private var preview: String {
        clip.text.prefix(200).split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private var detail: String {
        if copied { return "Kopyalandı" }
        return clip.pinned ? "Sabitlendi" : agoText(clip.date, now: now)
    }

    var body: some View {
        HStack(spacing: 4) {
            Button(action: action) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(preview).font(.system(size: 13, weight: .medium)).lineLimit(1)
                    Text(detail).font(.system(size: 12)).foregroundStyle(copied ? Palette.rose : Palette.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: 48)
            }
            .buttonStyle(PressStyle())
            Button(action: pin) {
                Image(systemName: clip.pinned ? "pin.fill" : "pin")
                    .foregroundStyle(clip.pinned ? Palette.rose : Palette.muted)
                    .frame(width: 34, height: 44)
            }
            .buttonStyle(PressStyle())
            .opacity(clip.pinned || hovering ? 1 : 0.45)
            .help(clip.pinned ? "Sabitlemeyi kaldır" : "Sabitle")
            .accessibilityLabel(clip.pinned ? "Sabitlemeyi kaldır" : "Sabitle")
        }
        .padding(.leading, 12)
        .padding(.trailing, 4)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Palette.veil(hovering ? 0.06 : 0)))
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.25), value: copied)
    }
}
