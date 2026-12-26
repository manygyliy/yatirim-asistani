import AppKit
import Security
import SwiftUI

/// Uygulama kaldırma: uygulamayı ve kalıntılarını Çöp'e taşır, son işlemi geri alır.
/// Kalıcı silme, yönetici şifresi, zorla kapatma ve internet yoktur.
final class UninstallStore: ObservableObject {
    enum Kind: String, CaseIterable {
        case apps, plugins, widgets
        var name: String { ["Uygulamalar", "Eklentiler", "Widget'lar"][Self.allCases.firstIndex(of: self)!] }
    }

    enum Screen { case list, detail, settings }

    struct Item: Identifiable, Hashable {
        let target: AppTarget
        /// Widget için taşıyan uygulama; seçilince onun kaldırma ekranı açılır.
        var host: AppTarget? = nil
        var title: String { target.name }
        var id: String { target.url.path }
    }

    struct DiskImage: Equatable {
        let volume: URL
        let image: URL?
    }

    @Published var kind: Kind
    @Published var query = ""
    @Published var screen: Screen = .list
    @Published private(set) var lists: [Kind: [Item]] = [:]
    @Published private(set) var sizes: [String: UInt64] = [:]
    @Published private(set) var target: AppTarget?
    @Published private(set) var widgetName: String?
    /// Akıllı silmede uygulama zaten Çöp'tedir.
    @Published private(set) var appGone = false
    @Published private(set) var leftovers: [Leftover] = []
    @Published var chosen: Set<String> = []
    @Published private(set) var finding = false
    @Published private(set) var busy = false
    @Published var notice: String?
    @Published private(set) var undoRecords: [TrashRecord] = []
    @Published private(set) var undoTitle: String?
    @Published private(set) var dmg: DiskImage?
    @Published private(set) var fullDisk = false
    @Published private(set) var protectedIDs: Set<String>
    @Published var smartDelete: Bool {
        didSet { defaults.set(smartDelete, forKey: "akilliSilme"); smartDelete ? watch() : stopWatching() }
    }
    @Published var startKind: Kind { didSet { defaults.set(startKind.rawValue, forKey: "kaldirAcilis") } }

    /// Akıllı silme bir uygulamanın Çöp'e atıldığını görünce çağrılır (ad, kalan boyut).
    var onOffer: ((String, UInt64) -> Void)?

    private let defaults = UserDefaults.standard
    private let queue = DispatchQueue(label: "damla.kaldir", qos: .userInitiated)
    private let sizeQueue = DispatchQueue(label: "damla.kaldir.boyut", qos: .utility)
    private let home = FileManager.default.homeDirectoryForCurrentUser
    private var known: [String: AppTarget] = [:]
    private var watchers: [DispatchSourceFileSystemObject] = []
    private var pendingCheck: DispatchWorkItem?
    private var sizing = false

    init() {
        let saved = UserDefaults.standard
        let start = Kind(rawValue: saved.string(forKey: "kaldirAcilis") ?? "") ?? .apps
        startKind = start
        kind = start
        smartDelete = saved.bool(forKey: "akilliSilme")
        protectedIDs = Set(saved.stringArray(forKey: "korunanlar") ?? [])
        if let data = saved.data(forKey: "sonSilinen"), let records = try? JSONDecoder().decode([TrashRecord].self, from: data) {
            undoRecords = records
            undoTitle = saved.string(forKey: "sonSilinenAd")
        }
    }

    /// Damla açılınca: akıllı silme açıksa izlemeye başlar.
    func start() {
        if smartDelete { watch() }
    }

    var appCount: Int { lists[.apps]?.count ?? 0 }

    var shown: [Item] {
        let all = lists[kind] ?? []
        let words = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !words.isEmpty else { return all }
        return all.filter { $0.title.lowercased().contains(words) || ($0.target.bundleID?.lowercased().contains(words) ?? false)
            || ($0.host?.name.lowercased().contains(words) ?? false) }
    }

    func appeared() {
        if screen == .settings { screen = .list }
        fullDisk = Self.hasFullDiskAccess(home: home)
        reload()
        #if ORNEK_PIL
        if let path = defaults.string(forKey: "ornekKaldir"), target == nil { open(URL(fileURLWithPath: path)) }
        if defaults.bool(forKey: "ornekAyar") { screen = .settings }
        #endif
    }

    // MARK: Listeler

    func reload() {
        let home = self.home
        queue.async { [weak self] in
            let apps = Self.scanApps(home: home)
            let plugins = Self.scanPlugins(home: home)
            let widgets = Self.scanWidgets(apps: apps, home: home)
            DispatchQueue.main.async {
                guard let self else { return }
                self.lists = [.apps: apps, .plugins: plugins, .widgets: widgets]
                self.known = Dictionary(apps.map { ($0.id, $0.target) }, uniquingKeysWith: { a, _ in a })
                self.measure(apps + plugins)
            }
        }
    }

    private func measure(_ items: [Item]) {
        guard !sizing else { return }
        let missing = items.map(\.target.url).filter { sizes[$0.path] == nil }
        guard !missing.isEmpty else { return }
        sizing = true
        sizeQueue.async { [weak self] in
            var batch: [String: UInt64] = [:]
            for (index, url) in missing.enumerated() {
                batch[url.path] = LeftoverFinder.size(of: url)
                if batch.count >= 8 || index == missing.count - 1 {
                    let ready = batch
                    batch = [:]
                    DispatchQueue.main.async { self?.sizes.merge(ready) { $1 } }
                }
            }
            DispatchQueue.main.async { self?.sizing = false }
        }
    }

    static func scanApps(home: URL) -> [Item] {
        let fm = FileManager.default
        var urls: [URL] = []
        for root in [URL(fileURLWithPath: "/Applications"), home.appendingPathComponent("Applications")] {
            guard let names = try? fm.contentsOfDirectory(atPath: root.path) else { continue }
            for name in names where !name.hasPrefix(".") {
                let url = root.appendingPathComponent(name)
                if name.hasSuffix(".app") { urls.append(url); continue }
                // Klasör içindeki uygulamalar (ör. Utilities, Adobe Photoshop 2025).
                var isFolder: ObjCBool = false
                guard fm.fileExists(atPath: url.path, isDirectory: &isFolder), isFolder.boolValue,
                      let inner = try? fm.contentsOfDirectory(atPath: url.path) else { continue }
                urls += inner.filter { $0.hasSuffix(".app") }.map { url.appendingPathComponent($0) }
            }
        }
        return items(urls)
    }

    static let pluginFolders = ["PreferencePanes", "Internet Plug-Ins", "QuickLook", "Screen Savers", "Spotlight",
                                "Audio/Plug-Ins/Components", "Audio/Plug-Ins/VST", "Audio/Plug-Ins/VST3", "Audio/Plug-Ins/HAL",
                                "Input Methods", "Services"]

    static func scanPlugins(home: URL) -> [Item] {
        let fm = FileManager.default
        var urls: [URL] = []
        for library in [home.appendingPathComponent("Library"), URL(fileURLWithPath: "/Library")] {
            for folder in pluginFolders {
                let root = library.appendingPathComponent(folder)
                guard let names = try? fm.contentsOfDirectory(atPath: root.path) else { continue }
                urls += names.filter { !$0.hasPrefix(".") && ($0 as NSString).pathExtension.count > 0 }.map { root.appendingPathComponent($0) }
            }
        }
        return items(urls)
    }

    /// Uygulamaların içindeki widget'lar ve eski ~/Library/Widgets öğeleri.
    static func scanWidgets(apps: [Item], home: URL) -> [Item] {
        let fm = FileManager.default
        var found: [Item] = []
        for app in apps {
            let plugins = app.target.url.appendingPathComponent("Contents/PlugIns")
            guard let names = try? fm.contentsOfDirectory(atPath: plugins.path) else { continue }
            for name in names where name.hasSuffix(".appex") {
                let url = plugins.appendingPathComponent(name)
                guard let info = NSDictionary(contentsOf: url.appendingPathComponent("Contents/Info.plist")) as? [String: Any],
                      let ext = info["NSExtension"] as? [String: Any],
                      (ext["NSExtensionPointIdentifier"] as? String) == "com.apple.widgetkit-extension",
                      let target = AppTarget.read(url) else { continue }
                found.append(Item(target: target, host: app.target))
            }
        }
        let legacy = home.appendingPathComponent("Library/Widgets")
        let old = ((try? fm.contentsOfDirectory(atPath: legacy.path)) ?? []).filter { $0.hasSuffix(".wdgt") }
        found += items(old.map { legacy.appendingPathComponent($0) })
        return found.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    private static func items(_ urls: [URL]) -> [Item] {
        var seen = Set<String>()
        return urls.compactMap { url -> Item? in
            guard seen.insert(url.path).inserted else { return nil }
            let target = AppTarget.read(url) ?? AppTarget(url: url, name: url.deletingPathExtension().lastPathComponent,
                                                         bundleName: nil, bundleID: nil, version: nil)
            return Item(target: target)
        }
        .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    // MARK: Kaldırma ekranı

    func select(_ item: Item) {
        if let host = item.host {
            open(host.url, widget: item.title)
        } else {
            show(item.target, gone: false, widget: nil)
        }
    }

    /// Sürüklenen ya da seçilen paketi açar.
    func open(_ url: URL, widget: String? = nil) {
        var bundle = url
        // Uygulamanın içinden bir dosya sürüklendiyse paketi bul.
        while !["app", "prefpane", "plugin", "qlgenerator", "saver", "component", "vst", "vst3", "appex", "wdgt", "mdimporter",
                "driver", "service", "bundle"].contains(bundle.pathExtension.lowercased()), bundle.pathComponents.count > 2 {
            bundle.deleteLastPathComponent()
        }
        if bundle.pathComponents.count <= 2 { bundle = url }
        guard let target = AppTarget.read(bundle) else {
            notice = "\(url.lastPathComponent) bir uygulama değil"
            screen = .list
            return
        }
        show(target, gone: false, widget: widget)
    }

    private func show(_ base: AppTarget, gone: Bool, widget: String?) {
        var target = base
        if !gone { (target.teamID, target.groups) = Self.signing(of: base.url) }
        self.target = target
        widgetName = widget
        appGone = gone
        leftovers = []
        chosen = []
        notice = nil
        dmg = Self.diskImage(for: target.url)
        screen = .detail
        find(target, includeApp: !gone)
    }

    private func find(_ target: AppTarget, includeApp: Bool) {
        finding = true
        let home = self.home
        queue.async { [weak self] in
            let found = LeftoverFinder.find(target, home: home, includeApp: includeApp)
            DispatchQueue.main.async {
                guard let self, self.target == target else { return }
                self.finding = false
                self.leftovers = found
                self.chosen = Set(found.filter(\.writable).map(\.id))
            }
        }
    }

    func back() {
        screen = .list
        target = nil
        leftovers = []
        notice = nil
    }

    var isProtected: Bool {
        guard let target else { return false }
        return Protection.isSystem(target) || isUserProtected(target)
    }

    var isSystemApp: Bool { target.map(Protection.isSystem) ?? false }

    func isUserProtected(_ target: AppTarget) -> Bool {
        protectedIDs.contains(target.bundleID ?? target.url.path)
    }

    func isProtected(_ target: AppTarget) -> Bool { Protection.isSystem(target) || isUserProtected(target) }

    func toggleProtection() {
        guard let target, !Protection.isSystem(target) else { return }
        let key = target.bundleID ?? target.url.path
        if protectedIDs.remove(key) == nil { protectedIDs.insert(key) }
        defaults.set(Array(protectedIDs), forKey: "korunanlar")
    }

    func unprotect(_ key: String) {
        protectedIDs.remove(key)
        defaults.set(Array(protectedIDs), forKey: "korunanlar")
    }

    func toggle(_ item: Leftover) {
        guard item.writable, !busy else { return }
        if chosen.remove(item.id) == nil { chosen.insert(item.id) }
    }

    var chosenBytes: UInt64 { leftovers.filter { chosen.contains($0.id) }.reduce(0) { $0 + $1.bytes } }

    var isRunning: Bool {
        guard let id = target?.bundleID, !appGone else { return false }
        return !NSRunningApplication.runningApplications(withBundleIdentifier: id).isEmpty
    }

    /// Seçilenleri Çöp'e taşır. Uygulama açıksa önce normal yolla kapanması istenir.
    func remove() {
        guard let target, !busy, !isProtected, !chosen.isEmpty else { return }
        busy = true
        notice = nil
        let running = target.bundleID.map { NSRunningApplication.runningApplications(withBundleIdentifier: $0) } ?? []
        running.forEach { _ = $0.terminate() }
        waitThenTrash(target, running: running, attemptsLeft: 20)
    }

    private func waitThenTrash(_ target: AppTarget, running: [NSRunningApplication], attemptsLeft: Int) {
        let open = running.filter { !$0.isTerminated }
        if !open.isEmpty {
            guard attemptsLeft > 0 else {
                busy = false
                notice = "\(target.name) kapanmadı, sana bir şey soruyor olabilir"
                return
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                self?.waitThenTrash(target, running: running, attemptsLeft: attemptsLeft - 1)
            }
            return
        }
        let urls = leftovers.filter { chosen.contains($0.id) }.map(\.url)
        let bytes = chosenBytes
        queue.async { [weak self] in
            let outcome = Trasher.trash(urls)
            DispatchQueue.main.async { self?.finished(target, outcome: outcome, bytes: bytes) }
        }
    }

    private func finished(_ target: AppTarget, outcome: Trasher.Outcome, bytes: UInt64) {
        busy = false
        if !outcome.moved.isEmpty { remember(outcome.moved, title: target.name) }
        if outcome.failed.isEmpty {
            notice = "\(target.name): \(outcome.moved.count) öğe Çöp'e taşındı, \(fileSizeText(bytes))"
            screen = .list
            self.target = nil
            leftovers = []
            sizes[target.url.path] = nil
            reload()
        } else {
            let left = Set(outcome.failed.map(\.path))
            leftovers = leftovers.filter { left.contains($0.url.path) || !chosen.contains($0.id) }
            chosen = left
            notice = "\(outcome.failed.count) öğe taşınamadı. Tam Disk Erişimi verip tekrar dene."
        }
    }

    private func remember(_ records: [TrashRecord], title: String) {
        undoRecords = records
        undoTitle = title
        defaults.set(try? JSONEncoder().encode(records), forKey: "sonSilinen")
        defaults.set(title, forKey: "sonSilinenAd")
    }

    var canUndo: Bool { !undoRecords.isEmpty && !busy }

    /// Son kaldırmayı geri alır: Çöp'teki öğeler eski yerlerine döner.
    func undo() {
        guard canUndo else { return }
        busy = true
        let records = undoRecords
        let title = undoTitle ?? "Son kaldırılan"
        queue.async { [weak self] in
            let failed = Trasher.restore(records)
            DispatchQueue.main.async {
                guard let self else { return }
                self.busy = false
                self.undoRecords = []
                self.undoTitle = nil
                self.defaults.removeObject(forKey: "sonSilinen")
                self.defaults.removeObject(forKey: "sonSilinenAd")
                self.notice = failed == 0 ? "\(title) geri yüklendi" : "\(failed) öğe geri konamadı; Çöp boşaltılmış olabilir"
                if self.screen == .detail, let target = self.target { self.find(target, includeApp: !self.appGone) }
                self.reload()
            }
        }
    }

    // MARK: Disk görüntüsü

    func eject() {
        guard let dmg else { return }
        do {
            try NSWorkspace.shared.unmountAndEjectDevice(at: dmg.volume)
            self.dmg = nil
            back()
            notice = "Disk çıkarıldı"
        } catch {
            notice = "Disk çıkarılamadı; içindeki uygulama açık olabilir"
        }
    }

    func trashImage() {
        guard let dmg, let image = dmg.image else { return }
        busy = true
        queue.async { [weak self] in
            try? NSWorkspace.shared.unmountAndEjectDevice(at: dmg.volume)
            let outcome = Trasher.trash([image])
            DispatchQueue.main.async {
                guard let self else { return }
                self.busy = false
                if outcome.failed.isEmpty {
                    self.remember(outcome.moved, title: image.lastPathComponent)
                    self.back()
                    self.notice = "\(image.lastPathComponent) Çöp'e taşındı"
                } else {
                    self.notice = "Disk görüntüsü taşınamadı"
                }
            }
        }
    }

    /// /Volumes altındaki bir uygulamanın hangi .dmg'den açıldığını bulur.
    static func diskImage(for url: URL) -> DiskImage? {
        let parts = url.standardizedFileURL.pathComponents
        guard parts.count > 2, parts[1] == "Volumes" else { return nil }
        let volume = URL(fileURLWithPath: "/Volumes/" + parts[2])
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
        process.arguments = ["info", "-plist"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        var image: URL?
        if (try? process.run()) != nil {
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            if let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
               let images = plist["images"] as? [[String: Any]] {
                for entry in images {
                    let mounts = (entry["system-entities"] as? [[String: Any]] ?? []).compactMap { $0["mount-point"] as? String }
                    if mounts.contains(volume.path), let path = entry["image-path"] as? String { image = URL(fileURLWithPath: path) }
                }
            }
        }
        return DiskImage(volume: volume, image: image)
    }

    // MARK: İmza bilgisi

    /// Ekip kimliği ve uygulama grupları (Group Containers'ı doğru bulmak için).
    static func signing(of url: URL) -> (String?, [String]) {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess, let code else { return (nil, []) }
        var info: CFDictionary?
        guard SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
              let dict = info as? [String: Any] else { return (nil, []) }
        let team = dict[kSecCodeInfoTeamIdentifier as String] as? String
        let entitlements = dict[kSecCodeInfoEntitlementsDict as String] as? [String: Any]
        let groups = entitlements?["com.apple.security.application-groups"] as? [String] ?? []
        return (team, groups)
    }

    // MARK: Tam Disk Erişimi

    static func hasFullDiskAccess(home: URL) -> Bool {
        let probes = ["Library/Safari", "Library/Containers/com.apple.stocks", "Library/Mail"]
        return probes.contains { (try? FileManager.default.contentsOfDirectory(atPath: home.appendingPathComponent($0).path)) != nil }
    }

    func openFullDiskSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: Akıllı silme

    /// Uygulamalar klasörlerini izler; bir uygulama kaybolup Çöp'e gidince kalıntılarını sorar.
    private func watch() {
        guard watchers.isEmpty else { return }
        if known.isEmpty {
            let home = self.home
            queue.async { [weak self] in
                let apps = Self.scanApps(home: home)
                DispatchQueue.main.async {
                    guard let self, self.known.isEmpty else { return }
                    self.known = Dictionary(apps.map { ($0.id, $0.target) }, uniquingKeysWith: { a, _ in a })
                }
            }
        }
        for path in ["/Applications", home.appendingPathComponent("Applications").path] {
            let fd = Darwin.open(path, O_EVTONLY)
            guard fd >= 0 else { continue }
            let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename, .delete], queue: .main)
            source.setEventHandler { [weak self] in self?.scheduleCheck() }
            source.setCancelHandler { close(fd) }
            source.resume()
            watchers.append(source)
        }
    }

    private func stopWatching() {
        watchers.forEach { $0.cancel() }
        watchers = []
    }

    private func scheduleCheck() {
        pendingCheck?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.checkForTrashedApps() }
        pendingCheck = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: work)
    }

    private func checkForTrashedApps() {
        let before = known
        let home = self.home
        queue.async { [weak self] in
            let now = Self.scanApps(home: home)
            let present = Set(now.map(\.id))
            let presentIDs = Set(now.compactMap(\.target.bundleID))
            var offers: [(AppTarget, [Leftover])] = []
            for (path, target) in before where !present.contains(path) {
                guard let id = target.bundleID, !presentIDs.contains(id), !Protection.isSystem(target) else { continue }
                // Başka bir yere taşındıysa (Çöp değil) dokunma.
                if let elsewhere = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id),
                   !elsewhere.path.contains("/.Trash/"), FileManager.default.fileExists(atPath: elsewhere.path) { continue }
                let found = LeftoverFinder.find(target, home: home, includeApp: false).filter(\.writable)
                if !found.isEmpty { offers.append((target, found)) }
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.known = Dictionary(now.map { ($0.id, $0.target) }, uniquingKeysWith: { a, _ in a })
                self.lists[.apps] = now
                guard let offer = offers.first, !self.busy else { return }
                let (target, found) = offer
                self.target = target
                self.widgetName = nil
                self.appGone = true
                self.dmg = nil
                self.leftovers = found
                self.chosen = Set(found.map(\.id))
                self.notice = nil
                self.screen = .detail
                self.onOffer?(target.name, found.reduce(0) { $0 + $1.bytes })
            }
        }
    }
}

// MARK: Görünüm

struct UninstallTab: View {
    @ObservedObject var store: UninstallStore

    var body: some View {
        ZStack(alignment: .top) {
            switch store.screen {
            case .list: list.transition(page(forward: false))
            case .detail: detail.transition(page(forward: true))
            case .settings: settings.transition(page(forward: true))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .clipped()
        .animation(.easeOut(duration: 0.26), value: store.screen)
        .padding(.top, 10)
        .onAppear { store.appeared() }
    }

    private func page(forward: Bool) -> AnyTransition {
        AnyTransition.asymmetric(insertion: .move(edge: forward ? .trailing : .leading),
                                 removal: .move(edge: forward ? .leading : .trailing))
    }

    // MARK: Liste

    private var list: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                ForEach(UninstallStore.Kind.allCases, id: \.self) { kind in
                    Chip(title: kind.name, selected: store.kind == kind, height: 30) { store.kind = kind }
                }
                IconButton(symbol: "gearshape", label: "Kaldırma ayarları") { store.screen = .settings }
            }
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(Palette.muted)
                TextField("Ara ya da uygulamayı buraya bırak", text: $store.query).textFieldStyle(.plain)
            }
            .padding(.horizontal, 12)
            .frame(height: 32)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.veil(0.08)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Palette.veil(0.2), style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
            resultBar
            let shown = store.shown
            if shown.isEmpty {
                Text(store.lists.isEmpty ? "Okunuyor" : store.query.isEmpty ? "Burada bir şey yok" : "Eşleşen yok")
                    .foregroundStyle(Palette.muted).padding(.horizontal, 12)
                Spacer(minLength: 0)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(shown) { item in
                            UninstallRow(item: item, size: store.sizes[item.id], locked: store.isProtected(item.target)) { store.select(item) }
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
        }
    }

    /// Son işlemin sonucu ve geri alma.
    @ViewBuilder private var resultBar: some View {
        if store.notice != nil || store.canUndo {
            HStack(spacing: 8) {
                Text(store.notice ?? "Son kaldırılan: \(store.undoTitle ?? "")")
                    .font(.system(size: 12)).foregroundStyle(Palette.rose).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if store.canUndo { undoButton }
            }
            .padding(.horizontal, 12)
        }
    }

    private var undoButton: some View {
        Button("Geri al") { withAnimation(.easeOut(duration: 0.26)) { store.undo() } }
            .buttonStyle(PressStyle())
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(Palette.pearl)
            .padding(.horizontal, 10)
            .frame(height: 24)
            .background(Capsule().fill(Palette.veil(0.14)))
            .keyboardShortcut("z", modifiers: .command)
            .help("Son kaldırmayı geri al (⌘Z)")
    }

    // MARK: Kaldırma

    private var detail: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let target = store.target {
                HStack(spacing: 10) {
                    IconButton(symbol: "chevron.left", label: "Geri") { store.back() }
                    Image(nsImage: NSWorkspace.shared.icon(forFile: target.url.path)).resizable().frame(width: 30, height: 30)
                        .opacity(store.appGone ? 0.5 : 1)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(store.widgetName ?? target.name).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                        Text(subtitle(target)).font(.system(size: 12)).foregroundStyle(Palette.muted).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    if !store.isSystemApp {
                        IconButton(symbol: store.isUserProtected(target) ? "lock.fill" : "lock.open",
                                   label: store.isUserProtected(target) ? "Korumayı kaldır" : "Koru",
                                   ink: store.isUserProtected(target) ? Palette.rose : Palette.pearl) { store.toggleProtection() }
                    }
                }
                if let line = warning {
                    Text(line).font(.system(size: 12)).foregroundStyle(Palette.rose).padding(.horizontal, 4)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let dmg = store.dmg {
                    HStack(spacing: 8) {
                        PrimaryButton(title: "Diski çıkar", quiet: true, enabled: !store.busy, height: 30) { store.eject() }
                        if dmg.image != nil {
                            PrimaryButton(title: "dmg'yi Çöp'e at", quiet: true, enabled: !store.busy, height: 30) { store.trashImage() }
                        }
                    }
                }
                if store.finding {
                    Text("Kalıntılar aranıyor").foregroundStyle(Palette.muted).padding(.horizontal, 4)
                    Spacer(minLength: 0)
                } else if store.leftovers.isEmpty {
                    Text("Kalan dosya bulunamadı").foregroundStyle(Palette.muted).padding(.horizontal, 4)
                    Spacer(minLength: 0)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(store.leftovers) { item in
                                LeftoverRow(item: item, chosen: store.chosen.contains(item.id), dimmed: store.isProtected) { store.toggle(item) }
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                }
                HStack(spacing: 8) {
                    PrimaryButton(title: removeTitle, enabled: !store.busy && !store.isProtected && !store.chosen.isEmpty) { store.remove() }
                    if store.canUndo {
                        PrimaryButton(title: "Geri al", quiet: true) { store.undo() }
                            .frame(width: 84)
                            .keyboardShortcut("z", modifiers: .command)
                    }
                }
            }
        }
    }

    private func subtitle(_ target: AppTarget) -> String {
        if store.appGone { return "Çöp'te, kalanları burada" }
        if let widget = store.widgetName, widget != target.name { return "\(target.name) içinde" }
        return [target.version.map { "Sürüm \($0)" }, target.bundleID].compactMap { $0 }.first ?? target.url.path
    }

    private var warning: String? {
        if store.isSystemApp { return "macOS'un parçası, korunuyor." }
        if store.isProtected { return "Korunanlar listende. Kaldırmak için kilidi aç." }
        if let notice = store.notice { return notice }
        if store.widgetName != nil { return "Widget, uygulamasıyla birlikte kaldırılır." }
        if store.dmg != nil { return "Disk görüntüsünden açılmış; kurulu değil." }
        if store.isRunning { return "Açık; kaldırırken normal yolla kapatılır." }
        if !store.fullDisk && store.leftovers.contains(where: { !$0.writable }) { return "Kilitli görünenler için yönetici izni gerekir." }
        return nil
    }

    private var removeTitle: String {
        if store.busy { return "Taşınıyor" }
        if store.chosen.isEmpty { return "Çöp'e taşı" }
        return "Çöp'e taşı, " + fileSizeText(store.chosenBytes)
    }

    // MARK: Ayarlar

    private var settings: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                IconButton(symbol: "chevron.left", label: "Geri") { store.screen = .list }
                Text("Kaldırma ayarları").font(.system(size: 14, weight: .semibold))
            }
            Button { store.smartDelete.toggle() } label: {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: store.smartDelete ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(store.smartDelete ? Palette.rose : Palette.muted).font(.system(size: 16))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Akıllı silme").fontWeight(.medium)
                        Text("Bir uygulamayı Çöp'e atınca kalanlarını bulup sorar.").font(.system(size: 12)).foregroundStyle(Palette.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.veil(0.08)))
            }
            .buttonStyle(PressStyle())
            Text("Açılışta göster").font(.system(size: 12)).foregroundStyle(Palette.muted).padding(.horizontal, 4)
            HStack(spacing: 6) {
                ForEach(UninstallStore.Kind.allCases, id: \.self) { kind in
                    Chip(title: kind.name, selected: store.startKind == kind, height: 30) { store.startKind = kind }
                }
            }
            HStack(spacing: 10) {
                Image(systemName: store.fullDisk ? "checkmark.shield" : "exclamationmark.shield")
                    .foregroundStyle(store.fullDisk ? Palette.rose : Palette.muted).font(.system(size: 16))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Tam Disk Erişimi").fontWeight(.medium)
                    Text(store.fullDisk ? "Açık, derin tarama yapılıyor." : "Derin tarama için aç. Şifre istenmez.")
                        .font(.system(size: 12)).foregroundStyle(Palette.muted)
                }
                Spacer(minLength: 0)
                if !store.fullDisk {
                    PrimaryButton(title: "Aç", quiet: true, height: 28) { store.openFullDiskSettings() }.frame(width: 52)
                }
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.veil(0.08)))
            Text(store.protectedIDs.isEmpty ? "Korunan uygulama yok. Kaldırma ekranındaki kilitle ekleyebilirsin."
                                            : "Korunanlar")
                .font(.system(size: 12)).foregroundStyle(Palette.muted).padding(.horizontal, 4)
                .fixedSize(horizontal: false, vertical: true)
            if !store.protectedIDs.isEmpty {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(store.protectedIDs.sorted(), id: \.self) { key in
                            HStack {
                                Image(systemName: "lock.fill").foregroundStyle(Palette.rose).font(.system(size: 11))
                                Text(protectedName(key)).lineLimit(1)
                                Spacer()
                                Button { store.unprotect(key) } label: { Image(systemName: "xmark").foregroundStyle(Palette.muted) }
                                    .buttonStyle(PressStyle()).accessibilityLabel("Korumayı kaldır")
                            }
                            .padding(.horizontal, 10)
                            .frame(height: 28)
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
            Spacer(minLength: 0)
        }
    }

    private func protectedName(_ key: String) -> String {
        store.lists.values.joined().first { ($0.target.bundleID ?? $0.target.url.path) == key }?.title ?? key
    }
}

private struct UninstallRow: View {
    let item: UninstallStore.Item
    let size: UInt64?
    let locked: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: item.target.url.path)).resizable().frame(width: 22, height: 22)
                VStack(alignment: .leading, spacing: 0) {
                    Text(item.title).fontWeight(.medium).lineLimit(1)
                    if let host = item.host {
                        Text(host.name).font(.system(size: 11)).foregroundStyle(Palette.muted).lineLimit(1)
                    }
                }
                Spacer(minLength: 4)
                if locked { Image(systemName: "lock.fill").font(.system(size: 10)).foregroundStyle(Palette.muted) }
                Text(size.map(fileSizeText) ?? " ").monospacedDigit().font(.system(size: 12)).foregroundStyle(Palette.muted)
            }
            .padding(.horizontal, 10)
            .frame(height: item.host == nil ? 34 : 40)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.veil(hovering ? 0.06 : 0)))
        }
        .buttonStyle(PressStyle())
        .onHover { hovering = $0 }
    }
}

private struct LeftoverRow: View {
    let item: Leftover
    let chosen: Bool
    let dimmed: Bool
    let action: () -> Void

    private var place: String {
        let parts = item.url.pathComponents
        if item.kind == "Uygulama" { return item.url.deletingLastPathComponent().path.replacingOccurrences(of: NSHomeDirectory(), with: "~") }
        return parts.suffix(2).joined(separator: "/")
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                ZStack {
                    Circle().strokeBorder(Palette.muted.opacity(0.7), lineWidth: 1.5)
                    Circle().fill(Palette.pearl).scaleEffect(chosen ? 1 : 0.01)
                    Image(systemName: item.writable ? "checkmark" : "lock.fill").font(.system(size: 8, weight: .bold))
                        .foregroundStyle(item.writable ? Palette.wine : Palette.muted).scaleEffect(chosen || !item.writable ? 1 : 0.01)
                }
                .frame(width: 16, height: 16)
                VStack(alignment: .leading, spacing: 0) {
                    Text(item.kind).font(.system(size: 12, weight: .medium)).lineLimit(1)
                    Text(place).font(.system(size: 11)).foregroundStyle(Palette.muted).lineLimit(1).truncationMode(.middle)
                }
                Spacer(minLength: 4)
                Text(fileSizeText(item.bytes)).monospacedDigit().font(.system(size: 12)).foregroundStyle(Palette.muted)
            }
            .padding(.horizontal, 8)
            .frame(height: 38)
            .opacity(item.writable && !dimmed ? 1 : 0.5)
        }
        .buttonStyle(PressStyle())
        .help(item.writable ? item.url.path : "Yönetici izni gerekir: \(item.url.path)")
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: chosen)
    }
}

/// Dosya boyutu, Finder gibi 1000 tabanlı; küçükler KB olarak.
func fileSizeText(_ bytes: UInt64) -> String {
    if bytes == 0 { return "0 KB" }
    if bytes < 1_000_000 { return "\(max(1, Int((Double(bytes) / 1000).rounded()))) KB" }
    if bytes < 1_000_000_000 { return "\(Int((Double(bytes) / 1_000_000).rounded())) MB" }
    return diskText(Int64(bytes))
}
