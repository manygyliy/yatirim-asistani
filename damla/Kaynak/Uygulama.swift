import AppKit
import Carbon.HIToolbox
import Combine
import SwiftUI
import UserNotifications

/// Kenarlıksız pencere varsayılan olarak tuş almaz; Esc ile kapanabilsin diye açılır.
final class DropPanel: NSPanel {
    var onCancel: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { onCancel?() }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSDraggingDestination {
    private let model = DamlaModel()
    private let colors = ColorStore()
    private let music = MusicStore()
    private let shelf = ShelfStore()
    private let uninstall = UninstallStore()
    private var seconds = 0
    private let banners = Banners()
    private var statusItem: NSStatusItem!
    private var panel: DropPanel!
    private var outsideClicks: Any?
    private var memoryChanges: AnyCancellable?
    private var countdownChanges: AnyCancellable?
    private var shownLevel = -1
    private var closedOutsideAt = Date.distantPast

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.target = self
        statusItem.button?.action = #selector(togglePanel)
        statusItem.button?.setAccessibilityLabel("Damla")
        makePanel()
        updateIcon(percent: 0)
        memoryChanges = model.$memory.sink { [weak self] memory in self?.updateIcon(percent: memory.percent) }
        statusItem.button?.imagePosition = .imageLeading
        statusItem.button?.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        model.onSecond = { [weak self] in self?.everySecond() }
        model.countdown.onFinish = { [weak self] in self?.countdownFinished() }
        countdownChanges = model.countdown.$end.sink { [weak self] end in
            if end != nil { self?.banners.askPermission() }
            DispatchQueue.main.async { self?.updateCountdownTitle() }
        }
        // Dosyalar simgenin üstüne sürüklenince raf açılır.
        statusItem.button?.window?.registerForDraggedTypes([.fileURL])
        statusItem.button?.window?.delegate = self
        registerHotKeys()
        model.start()
        LoginItem.shared.prepare()
        uninstall.onOffer = { [weak self] name, bytes in self?.offerLeftovers(name, bytes) }
        banners.onTap = { [weak self] tab in self?.show(tab) }
        uninstall.start()
    }

    func applicationWillTerminate(_ notification: Notification) { model.stopAwake() }

    private func makePanel() {
        let tallest = DamlaTab.panelHeight(favorites: [])
        let size = NSSize(width: RootView.width + RootView.margin * 2, height: tallest + RootView.margin + 6)
        panel = DropPanel(contentRect: NSRect(origin: .zero, size: size),
                          styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .popUpMenu
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.animationBehavior = .none
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.onCancel = { [weak self] in self?.closePanel() }
        let hosting = NSHostingView(rootView: RootView(model: model, stores: Stores(colors: colors, music: music, shelf: shelf, uninstall: uninstall), actions: PanelActions(
            close: { [weak self] in self?.closePanel() },
            pickColor: { [weak self] slot in self?.pickColor(slot, copies: false) },
            grabText: { [weak self] in self?.grabText() },
            chooseFiles: { [weak self] in self?.chooseFiles() },
            airDrop: { [weak self] in self?.airDrop() })))
        hosting.sizingOptions = []
        panel.contentView = hosting
        panel.setContentSize(size)
    }

    @objc private func togglePanel() {
        if model.isOpen { return closePanel() }
        // Simgeye tıklamak paneli az önce dış tıklama olarak kapattıysa yeniden açma.
        if Date().timeIntervalSince(closedOutsideAt) > 0.25 {
            #if ORNEK_PIL
            model.tab = DamlaTab(rawValue: UserDefaults.standard.string(forKey: "ornekSekme") ?? "") ?? .status
            #else
            model.tab = .home
            #endif
            openPanel()
        }
    }

    // MARK: Kısayollar, damlalık, ekran yazısı

    private func registerHotKeys() {
        HotKeys.shared.register(kVK_ANSI_D) { [weak self] in self?.togglePanel() }
        HotKeys.shared.register(kVK_ANSI_C) { [weak self] in self?.pickColor(.front, copies: true) }
        HotKeys.shared.register(kVK_ANSI_T) { [weak self] in self?.grabText() }
    }

    /// Panel seçilecek yeri kapatmasın diye önce kapanır, iş bitince geri gelir.
    private func afterClosing(_ work: @escaping () -> Void) {
        let wait = model.isOpen ? DropReveal.closingTime + 0.1 : 0
        closePanel()
        DispatchQueue.main.asyncAfter(deadline: .now() + wait, execute: work)
    }

    private func show(_ tab: DamlaTab) {
        model.tab = tab
        if !model.isOpen { openPanel() }
    }

    private func pickColor(_ slot: ColorStore.Slot, copies: Bool) {
        let wasOpen = model.isOpen
        afterClosing { [weak self] in
            self?.colors.pick(slot) { picked in
                if picked && copies { self?.colors.copy(slot) }
                if picked || wasOpen { self?.show(.color) }
            }
        }
    }

    private func grabText() {
        let wasOpen = model.isOpen
        model.clipNotice = nil
        afterClosing { [weak self] in
            ScreenText.grab { outcome in
                guard let self else { return }
                switch outcome {
                case .text(let text): self.model.addScreenText(text)
                case .empty: self.model.clipNotice = "Seçtiğin alanda yazı bulunamadı."
                case .needsPermission:
                    self.model.clipNotice = "Ekran kaydı izni gerekiyor: Sistem Ayarları > Gizlilik ve Güvenlik. İzin verince Damla'yı yeniden aç."
                case .cancelled: if !wasOpen { return }
                }
                self.show(.clips)
            }
        }
    }

    // MARK: Raf

    func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard sender.draggingPasteboard.canReadObject(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) else { return [] }
        show(.shelf)
        return .copy
    }

    func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let found = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])
        guard let urls = found as? [URL], !urls.isEmpty else { return false }
        shelf.add(urls)
        return true
    }

    private func chooseFiles() {
        afterClosing { [weak self] in
            NSApplication.shared.activate(ignoringOtherApps: true)
            let dialog = NSOpenPanel()
            dialog.allowsMultipleSelection = true
            dialog.canChooseDirectories = true
            dialog.prompt = "Rafa ekle"
            if dialog.runModal() == .OK { self?.shelf.add(dialog.urls) }
            self?.show(.shelf)
        }
    }

    private func airDrop() {
        shelf.dropMissing()
        let files = shelf.files
        guard !files.isEmpty else { return }
        afterClosing {
            NSApplication.shared.activate(ignoringOtherApps: true)
            NSSharingService(named: .sendViaAirDrop)?.perform(withItems: files)
        }
    }

    // MARK: Akıllı silme

    /// Çöp'e atılan uygulamanın kalanları bulundu: bildirim gösterir, izin yoksa paneli açar.
    private func offerLeftovers(_ name: String, _ bytes: UInt64) {
        banners.askPermission()
        banners.show(title: "\(name) Çöp'e atıldı", body: "Kalan dosyaları: \(memoryText(bytes)). Bakmak için dokun.", tab: .uninstall) { [weak self] in
            self?.show(.uninstall)
        }
    }

    // MARK: Zamanlayıcı

    private func everySecond() {
        seconds += 1
        updateCountdownTitle()
        if seconds % 3 == 0, model.isOpen, model.tab == .music || (model.tab == .home && model.favorites.contains(.music)) {
            music.refresh()
        }
    }

    private func updateCountdownTitle() {
        let title = model.countdown.isRunning ? " " + clockText(model.countdown.remaining(now: Date())) : ""
        if statusItem.button?.title != title { statusItem.button?.title = title }
    }

    private func countdownFinished() {
        NSSound(named: "Glass")?.play()
        banners.show(title: "Süre doldu", body: "\(model.countdown.minutes) dakika bitti.") { [weak self] in
            // Bildirim izni yoksa panel açılır.
            self?.show(.timer)
        }
    }

    private func openPanel() {
        guard let button = statusItem.button, let window = button.window else { return }
        let anchor = window.convertToScreen(button.convert(button.bounds, to: nil))
        var x = anchor.midX - panel.frame.width / 2
        if let visible = (window.screen ?? NSScreen.main)?.visibleFrame {
            // Kart ekrana 8 piksel boşlukla sığsın; saydam kenar taşabilir.
            let edge = RootView.margin - 8
            x = min(max(x, visible.minX - edge), visible.maxX + edge - panel.frame.width)
        }
        panel.setFrameOrigin(NSPoint(x: x, y: anchor.minY - panel.frame.height))
        model.iconAnchor = min(0.95, max(0.05, (anchor.midX - x - RootView.margin) / RootView.width))
        panel.makeKeyAndOrderFront(nil)
        model.opened()
        music.refresh()
        outsideClicks = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            self?.closedOutsideAt = Date()
            self?.closePanel()
        }
    }

    private func closePanel() {
        guard model.isOpen else { return }
        model.isOpen = false
        model.clipNotice = nil
        if let outsideClicks { NSEvent.removeMonitor(outsideClicks) }
        outsideClicks = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + DropReveal.closingTime + 0.05) { [weak self] in
            guard let self, !self.model.isOpen else { return }
            self.panel.orderOut(nil)
        }
    }

    /// Menü çubuğundaki küre, bellek doluluğunu gösterir.
    private func updateIcon(percent: Int) {
        guard percent != shownLevel else { return }
        shownLevel = percent
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            NSColor.black.set()
            let ring = NSBezierPath(ovalIn: NSRect(x: 1.75, y: 1.75, width: 14.5, height: 14.5))
            ring.lineWidth = 1.5
            ring.stroke()
            NSBezierPath(ovalIn: NSRect(x: 3.5, y: 3.5, width: 11, height: 11)).addClip()
            let y = 3.5 + 11 * CGFloat(percent) / 100
            let water = NSBezierPath()
            water.move(to: NSPoint(x: 3, y: 3))
            water.line(to: NSPoint(x: 3, y: y))
            water.curve(to: NSPoint(x: 15, y: y), controlPoint1: NSPoint(x: 7, y: y + 2.2), controlPoint2: NSPoint(x: 11, y: y - 2.2))
            water.line(to: NSPoint(x: 15, y: 3))
            water.close()
            water.fill()
            return true
        }
        image.isTemplate = true
        statusItem.button?.image = image
        statusItem.button?.toolTip = "Damla: bellek %\(percent)"
    }
}

/// Zamanlayıcı bildirimleri.
final class Banners: NSObject, UNUserNotificationCenterDelegate {
    private let center = UNUserNotificationCenter.current()

    override init() {
        super.init()
        center.delegate = self
    }

    func askPermission() { center.requestAuthorization(options: [.alert]) { _, _ in } }

    /// Bildirime dokunulunca açılacak sekme.
    var onTap: ((DamlaTab) -> Void)?

    func show(title: String, body: String, tab: DamlaTab? = nil, otherwise: @escaping () -> Void) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        if let tab { content.userInfo = ["sekme": tab.rawValue] }
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        center.add(request) { [center] _ in
            center.getNotificationSettings { settings in
                if settings.authorizationStatus != .authorized { DispatchQueue.main.async { otherwise() } }
            }
        }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let raw = response.notification.request.content.userInfo["sekme"] as? String
        if let tab = raw.flatMap(DamlaTab.init(rawValue:)) { DispatchQueue.main.async { self.onTap?(tab) } }
        completionHandler()
    }
}

@main
struct DamlaMain {
    @MainActor private static let delegate = AppDelegate()

    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        app.run()
    }
}
