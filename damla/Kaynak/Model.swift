import AppKit
import SwiftUI

enum DamlaTab: String, CaseIterable {
    case home, memory, music, shelf, clips, color, timer, awake, cpu, disk, status, uninstall

    /// Ana ekranda seçilebilenler. Belleğin orada kendi kartı var.
    static let features = allCases.filter { $0 != .home && $0 != .memory }
    private static let usual: [DamlaTab] = [.music, .shelf, .clips, .color]

    /// Kayıtlı seçimi okur. Eski sürümde Bellek seçiliyse yerine sıradaki özellik gelir.
    static func favorites(from saved: [String]?) -> [DamlaTab] {
        guard let saved else { return usual }
        var chosen = saved.compactMap(DamlaTab.init(rawValue:)).filter(features.contains)
        if saved.contains(DamlaTab.memory.rawValue), let extra = usual.first(where: { !chosen.contains($0) }) { chosen.append(extra) }
        return Array(chosen.prefix(4))
    }

    /// Altta hep duran çubuk: ana ekran ve büyük durmayan özellikler.
    static func dock(favorites: [DamlaTab]) -> [DamlaTab] { [.home] + features.filter { !favorites.contains($0) } }
    static func dockColumns(_ count: Int) -> Int { count <= 7 ? count : (count + 1) / 2 }
    /// Bütün ekranlar aynı boydadır; böylece alt çubuk tıklayınca yerinden oynamaz.
    static func panelHeight(favorites: [DamlaTab]) -> CGFloat { dock(favorites: favorites).count <= 7 ? 432 : 482 }

    /// Ekranların soldan sağa sırası; geçişin yönünü belirler.
    static func position(of tab: DamlaTab, favorites: [DamlaTab]) -> Double {
        if let index = dock(favorites: favorites).firstIndex(of: tab) { return Double(index) }
        return 0.5
    }

    private var info: (name: String, symbol: String) {
        switch self {
        case .home: return ("Ana ekran", "house")
        case .memory: return ("Bellek", "memorychip")
        case .music: return ("Müzik", "music.note")
        case .shelf: return ("Raf", "tray")
        case .clips: return ("Pano", "doc.on.clipboard")
        case .color: return ("Renk", "eyedropper")
        case .timer: return ("Süre", "timer")
        case .awake: return ("Uyanık", "sun.max")
        case .cpu: return ("İşlemci", "waveform.path.ecg")
        case .disk: return ("Disk", "internaldrive")
        case .status: return ("Durum", "bolt")
        case .uninstall: return ("Kaldır", "trash")
        }
    }

    var name: String { info.name }
    var symbol: String { info.symbol }
}

enum AwakeLength: Int, CaseIterable {
    case half, one, two, forever

    var name: String { ["30 dk", "1 saat", "2 saat", "Süresiz"][rawValue] }
    var seconds: TimeInterval? { [1800, 3600, 7200, nil][rawValue] }
}

/// Uygulamanın durumu. Bütün değişiklikler ana iş parçacığında yapılır.
final class DamlaModel: ObservableObject {
    @Published var isOpen = false
    /// Simgenin panele göre yatay yeri (0-1); açılış damlası buradan düşer.
    @Published var iconAnchor: CGFloat = 0.5
    @Published var tab: DamlaTab = .home {
        willSet {
            guard newValue != tab else { return }
            movesForward = DamlaTab.position(of: newValue, favorites: favorites) >= DamlaTab.position(of: tab, favorites: favorites)
        }
    }
    /// Son geçiş sağdaki bir ekrana mı?
    private(set) var movesForward = true
    /// Ana ekranda büyük duranlar, en çok 4.
    @Published private(set) var favorites: [DamlaTab] = DamlaTab.favorites(from: UserDefaults.standard.stringArray(forKey: "favoriler"))
    /// Ana ekran düzenleniyor: tema ve özellik seçimi.
    @Published var editingHome = false
    @Published var memory = MemoryInfo()
    @Published var cpu = 0
    @Published var apps: [AppUsage] = []
    @Published var disks: [DiskInfo] = []
    @Published var selected: Set<pid_t> = []
    @Published var closing = false
    @Published var sweeping = false
    @Published var notice: String?
    @Published var battery: BatteryInfo?
    @Published var network = NetworkSpeed()
    @Published var diskSpeed = NetworkSpeed()
    @Published var clips: [Clip] = []
    @Published var clipQuery = ""
    @Published var clipNotice: String?
    @Published var copiedID: UUID?
    @Published var awakeLength: AwakeLength = .one
    @Published var isAwake = false
    @Published var awakeEnd: Date?
    @Published var now = Date()

    let countdown = Countdown()
    /// Her saniye çalışır (menü çubuğundaki geri sayım için).
    var onSecond: (() -> Void)?

    private let pinKey = "sabitMetinler"
    private let reader = SystemReader()
    private var fastTimer: Timer?
    private var tick = 0
    private var reading = false
    private var pasteCount = NSPasteboard.general.changeCount
    private var activity: NSObjectProtocol?

    func start() {
        let pins = UserDefaults.standard.stringArray(forKey: pinKey) ?? []
        clips = pins.map { Clip(id: UUID(), text: $0, date: Date(), pinned: true) }
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.everySecond() }
        timer.tolerance = 0.2
        RunLoop.main.add(timer, forMode: .common)
        fastTimer = timer
        refresh()
    }

    func opened() {
        now = Date()
        notice = nil
        #if ORNEK_PIL
        notice = UserDefaults.standard.string(forKey: "ornekNot")
        #endif
        clipQuery = ""
        editingHome = false
        selected = []
        isOpen = true
        refresh()
    }

    private func everySecond() {
        tick += 1
        checkPasteboard()
        if let end = awakeEnd, Date() >= end { stopAwake() }
        countdown.tick(now: Date())
        onSecond?()
        if isOpen {
            now = Date()
            if tick % 2 == 0 { refresh() }
        } else if tick % 5 == 0 {
            refresh()
        }
    }

    func toggleFavorite(_ tab: DamlaTab) {
        if favorites.contains(tab) {
            favorites.removeAll { $0 == tab }
        } else if favorites.count < 4 {
            favorites.append(tab)
        }
        UserDefaults.standard.set(favorites.map(\.rawValue), forKey: "favoriler")
    }

    var memoryTitle: String { memory.strained ? "Bellek zorlanıyor" : "Bellek rahat" }
    var memoryDetail: String { notice ?? "\(memoryText(memory.used)) / \(memoryText(memory.total)) kullanılıyor" }

    // MARK: Ölçüm

    /// Kapatılması anlamlı olan, Dock'ta görünen uygulamalar. Finder ve Damla hariç.
    private func closableApps() -> [NSRunningApplication] {
        NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && !$0.isTerminated && $0.processIdentifier > 0
                && $0.processIdentifier != getpid() && $0.bundleIdentifier != "com.apple.finder"
        }
    }

    private func refresh() {
        guard !reading, !sweeping else { return }
        reading = true
        let detailed = isOpen
        let list = detailed ? closableApps().map {
            SystemReader.RunningApp(pid: $0.processIdentifier, name: $0.localizedName ?? "Uygulama",
                                    path: $0.bundleURL?.path ?? "")
        } : []
        let reader = self.reader
        reader.queue.async { [weak self] in
            let memory = reader.memory()
            let cpu = detailed ? reader.cpu() : nil
            let apps = detailed ? reader.usage(of: list) : nil
            let disks = detailed ? reader.disks() : nil
            let battery = detailed ? reader.battery() : nil
            let network = detailed ? reader.network() : nil
            let diskSpeed = detailed ? reader.diskSpeed() : nil
            DispatchQueue.main.async {
                guard let self else { return }
                self.reading = false
                withAnimation(.spring(response: 0.9, dampingFraction: 0.75)) {
                    if let memory, memory != self.memory { self.memory = memory }
                    if let cpu { self.cpu = cpu }
                    if detailed, battery != self.battery { self.battery = battery }
                    if let network { self.network = network }
                    if let diskSpeed { self.diskSpeed = diskSpeed }
                    if let disks, disks != self.disks { self.disks = disks }
                    if let apps {
                        self.apps = apps
                        self.selected.formIntersection(apps.map(\.pid))
                    }
                }
            }
        }
    }

    var appsByMemory: [AppUsage] { apps.sorted { $0.bytes > $1.bytes } }
    var appsByCPU: [AppUsage] { Array(apps.sorted { ($0.cpu, $0.name) > ($1.cpu, $1.name) }.prefix(3)) }
    /// İşlemciyi gerçekten kullananlar; boşta bekleyenler listelenmez.
    var busyApps: [AppUsage] { appsByCPU.filter { $0.cpu >= 1 } }
    var isQuiet: Bool { busyApps.isEmpty && cpu <= 45 }
    /// Uygulama olmayan her şeyin payı: macOS ve arka plan işleri.
    var systemCPU: Double { max(0, Double(cpu) - apps.reduce(0) { $0 + $1.cpu }) }
    var selectedBytes: UInt64 { apps.filter { selected.contains($0.pid) }.reduce(0) { $0 + $1.bytes } }

    // MARK: Rahatlat

    var isBusy: Bool { closing || sweeping }

    /// Hiçbir uygulamayı kapatmadan bellek boşaltır.
    func sweep() {
        guard !isBusy else { return }
        sweeping = true
        notice = nil
        let reader = self.reader
        reader.queue.async { [weak self] in
            let outcome = reader.sweep()
            DispatchQueue.main.async {
                guard let self else { return }
                self.sweeping = false
                switch outcome {
                case .freed(let bytes): self.notice = memoryText(bytes) + " boşaltıldı"
                case .nothingToFree: self.notice = "Boşaltılacak bellek yoktu"
                case .strainedHolding: self.notice = "Bellek sıkıştırılıyor, Mac idare ediyor"
                case .failed: self.notice = "Bellek okunamadı, tekrar dene"
                }
                self.refresh()
            }
        }
    }

    func toggle(_ pid: pid_t) {
        guard !isBusy else { return }
        notice = nil
        if selected.remove(pid) == nil { selected.insert(pid) }
    }

    /// Seçilenlere normal "Çık" isteği gönderir. Zorla kapatma yoktur.
    func relieve() {
        let targets = closableApps().filter { selected.contains($0.processIdentifier) }
        guard !targets.isEmpty, !isBusy else { return }
        closing = true
        notice = nil
        targets.forEach { _ = $0.terminate() }
        waitForClosing(targets, attemptsLeft: 16)
    }

    private func waitForClosing(_ targets: [NSRunningApplication], attemptsLeft: Int) {
        let open = targets.filter { !$0.isTerminated }
        if open.isEmpty || attemptsLeft == 0 {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) {
                closing = false
                selected = []
                if let first = open.first {
                    notice = open.count == 1 ? "\(first.localizedName ?? "Uygulama") kapanmadı, sana bir şey soruyor olabilir"
                                             : "\(open.count) uygulama kapanmadı, sana bir şey soruyor olabilir"
                }
            }
            refresh()
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.waitForClosing(targets, attemptsLeft: attemptsLeft - 1)
        }
    }

    // MARK: Uyanık

    func setAwakeLength(_ length: AwakeLength) {
        awakeLength = length
        if isAwake { startAwake() }
    }

    func toggleAwake() { isAwake ? stopAwake() : startAwake() }

    private func startAwake() {
        if activity == nil {
            activity = ProcessInfo.processInfo.beginActivity(options: [.idleSystemSleepDisabled], reason: "Damla: Uyanık tut")
        }
        now = Date()
        awakeEnd = awakeLength.seconds.map { now.addingTimeInterval($0) }
        isAwake = true
    }

    func stopAwake() {
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
        awakeEnd = nil
        isAwake = false
    }

    // MARK: Pano

    private func checkPasteboard() {
        let board = NSPasteboard.general
        guard board.changeCount != pasteCount else { return }
        pasteCount = board.changeCount
        // Şifre yöneticilerinin gizli veya geçici işaretlediği kopyalar alınmaz.
        let secret = ["org.nspasteboard.ConcealedType", "org.nspasteboard.TransientType", "com.agilebits.onepassword"]
        let types = (board.types ?? []).map(\.rawValue)
        guard !types.contains(where: secret.contains) else { return }
        guard let text = board.string(forType: .string), text.utf8.count <= 200_000 else { return }
        clips = addingClip(text, to: clips, at: Date())
    }

    func copy(_ clip: Clip) {
        let board = NSPasteboard.general
        board.clearContents()
        board.setString(clip.text, forType: .string)
        pasteCount = board.changeCount
        copiedID = clip.id
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { [weak self] in
            if self?.copiedID == clip.id { self?.copiedID = nil }
        }
    }

    /// Ekrandan okunan yazıyı panoya ve geçmişe koyar.
    func addScreenText(_ text: String) {
        clips = addingClip(text, to: clips, at: Date())
        if let clip = clips.first(where: { $0.text == text }) { copy(clip) }
    }

    /// Sabitlenenler Damla kapansa da kalır.
    func togglePin(_ clip: Clip) {
        clips = arranged(clips.map { item in
            var item = item
            if item.id == clip.id { item.pinned.toggle() }
            return item
        })
        UserDefaults.standard.set(clips.filter(\.pinned).map(\.text), forKey: pinKey)
    }

    /// Sabitlenenlere dokunmaz.
    func clearClips() { clips = clips.filter(\.pinned) }
}
