import AppKit
import SwiftUI

extension RGB {
    init?(_ color: NSColor) {
        guard let c = color.usingColorSpace(.sRGB) else { return nil }
        self.init(r: Double(c.redComponent), g: Double(c.greenComponent), b: Double(c.blueComponent))
    }

    var color: Color { Color(.sRGB, red: Double(red) / 255, green: Double(green) / 255, blue: Double(blue) / 255, opacity: 1) }
    /// Bu rengin üstünde okunan yazı rengi.
    var ink: Color { luminance > 0.18 ? .black : .white }
}

/// Seçilen iki renk, biçim ve geçmiş. Bu Mac'te saklanır.
final class ColorStore: ObservableObject {
    enum Slot { case front, back }

    @Published var front: RGB { didSet { save() } }
    @Published var back: RGB { didSet { save() } }
    @Published var format: ColorFormat { didSet { save() } }
    @Published private(set) var history: [RGB] { didSet { save() } }
    @Published var copied: Slot?
    private var active: Slot = .front
    private var sampler: NSColorSampler?
    private let defaults = UserDefaults.standard

    init() {
        let saved = UserDefaults.standard
        front = saved.string(forKey: "renkOn").flatMap { RGB(hex: $0) } ?? RGB(red: 255, green: 138, blue: 102)
        back = saved.string(forKey: "renkArka").flatMap { RGB(hex: $0) } ?? RGB(red: 42, green: 16, blue: 25)
        format = saved.string(forKey: "renkBicim").flatMap { ColorFormat(rawValue: $0) } ?? .hex
        history = (saved.stringArray(forKey: "renkGecmis") ?? []).compactMap { RGB(hex: $0) }
    }

    /// Ekran damlalığını açar. Vazgeçilirse `false` döner.
    func pick(_ slot: Slot, done: @escaping (Bool) -> Void) {
        guard sampler == nil else { return }
        let sampler = NSColorSampler()
        self.sampler = sampler
        sampler.show { [weak self] picked in
            DispatchQueue.main.async {
                guard let self else { return }
                self.sampler = nil
                guard let picked, let rgb = RGB(picked) else { return done(false) }
                self.active = slot
                self.use(rgb)
                self.history = Array(([rgb] + self.history.filter { $0 != rgb }).prefix(9))
                done(true)
            }
        }
    }

    /// Rengi en son değiştirilen yere koyar.
    func use(_ rgb: RGB) {
        if active == .front { front = rgb } else { back = rgb }
    }

    func swap() { (front, back) = (back, front) }

    func value(_ slot: Slot) -> RGB { slot == .front ? front : back }

    func copy(_ slot: Slot) {
        let board = NSPasteboard.general
        board.clearContents()
        board.setString(format.text(value(slot)), forType: .string)
        active = slot
        copied = slot
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { [weak self] in
            if self?.copied == slot { self?.copied = nil }
        }
    }

    private func save() {
        defaults.set(front.hex, forKey: "renkOn")
        defaults.set(back.hex, forKey: "renkArka")
        defaults.set(format.rawValue, forKey: "renkBicim")
        defaults.set(history.map(\.hex), forKey: "renkGecmis")
    }
}
