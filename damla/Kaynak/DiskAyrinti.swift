import AppKit
import SwiftUI

/// Diskte en çok yer kaplayan yerlerin boyutu. Yalnızca okur, hiçbir şey silmez.
final class FolderStore: ObservableObject {
    static let shared = FolderStore()

    struct Place: Identifiable {
        let id: String
        let name: String
        let symbol: String
        let folders: [URL]
        var skipping: URL?
    }

    /// İzin penceresi çıkaran klasörler (Masaüstü, İndirilenler) bilerek yok.
    static let places: [Place] = {
        let library = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library")
        let caches = library.appendingPathComponent("Caches")
        let adobe = library.appendingPathComponent("Application Support/Adobe/Common")
        let adobeCache = caches.appendingPathComponent("Adobe")
        return [
            Place(id: "uygulamalar", name: "Uygulamalar", symbol: "square.grid.2x2", folders: [URL(fileURLWithPath: "/Applications")]),
            Place(id: "adobe", name: "Adobe önbelleği", symbol: "film",
                  folders: [adobe.appendingPathComponent("Media Cache Files"), adobe.appendingPathComponent("Media Cache"), adobeCache]),
            Place(id: "onbellek", name: "Diğer önbellekler", symbol: "archivebox", folders: [caches], skipping: adobeCache)
        ].filter { place in place.folders.contains { FileManager.default.fileExists(atPath: $0.path) } }
    }()

    /// Son ölçüm saklanır; ekran açılınca hemen görünür.
    @Published private(set) var sizes: [String: Int64] =
        (UserDefaults.standard.dictionary(forKey: "klasorBoyutlari") as? [String: NSNumber])?.mapValues(\.int64Value) ?? [:]
    private let queue = DispatchQueue(label: "app.damla.klasor", qos: .utility)
    private var measuredAt = Date.distantPast
    private var busy = false

    /// En çok 10 dakikada bir yeniden ölçer.
    func refresh() {
        guard !busy, Date().timeIntervalSince(measuredAt) > 600 else { return }
        busy = true
        queue.async { [weak self] in
            for place in Self.places {
                let size = place.folders.reduce(Int64(0)) { $0 + folderSize($1, skipping: place.skipping) }
                DispatchQueue.main.async { self?.sizes[place.id] = size }
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.busy = false
                self.measuredAt = Date()
                UserDefaults.standard.set(self.sizes.mapValues { NSNumber(value: $0) }, forKey: "klasorBoyutlari")
            }
        }
    }

    func show(_ place: Place) {
        guard let folder = place.folders.first(where: { FileManager.default.fileExists(atPath: $0.path) }) else { return }
        NSWorkspace.shared.open(folder)
    }
}

struct DiskTab: View {
    let speed: NetworkSpeed
    /// Mac'in kendi diski dışındakiler.
    let externals: [DiskInfo]
    let close: () -> Void
    @ObservedObject private var folders: FolderStore

    init(speed: NetworkSpeed, externals: [DiskInfo], close: @escaping () -> Void) {
        self.speed = speed
        self.externals = externals
        self.close = close
        self.folders = FolderStore.shared
    }

    var body: some View {
        VStack(spacing: 6) {
            SpeedCards(speed: speed, titles: ("Okuma", "Yazma"), compact: true)
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(externals) { disk in
                        row(symbol: "externaldrive", name: disk.name, value: diskText(disk.free) + " boş") {
                            NSWorkspace.shared.open(URL(fileURLWithPath: disk.id))
                            close()
                        }
                    }
                    ForEach(FolderStore.places) { place in
                        row(symbol: place.symbol, name: place.name, value: folders.sizes[place.id].map(diskText) ?? "Ölçülüyor") {
                            folders.show(place)
                            close()
                        }
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
        .onAppear { folders.refresh() }
    }

    private func row(symbol: String, name: String, value: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: symbol).foregroundStyle(Palette.rose).frame(width: 18)
                Text(name).fontWeight(.medium).lineLimit(1)
                Spacer()
                Text(value).monospacedDigit().foregroundStyle(Palette.muted)
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(Palette.muted)
            }
            .padding(.horizontal, 6)
            .frame(height: 28)
        }
        .buttonStyle(PressStyle())
        .help("Finder'da aç")
    }
}
