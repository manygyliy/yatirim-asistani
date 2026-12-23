import AppKit
import SwiftUI

/// Geçici dosya rafı. Yalnızca dosyaların yerini tutar; dosyaları kopyalamaz, taşımaz, silmez.
final class ShelfStore: ObservableObject {
    @Published private(set) var files: [URL] = []

    func add(_ urls: [URL]) {
        for url in urls where url.isFileURL && !files.contains(url) { files.append(url) }
    }

    func remove(_ url: URL) { files.removeAll { $0 == url } }
    func clear() { files = [] }
    /// Bu arada silinmiş veya taşınmış dosyaları listeden düşürür.
    func dropMissing() {
        let present = files.filter { FileManager.default.fileExists(atPath: $0.path) }
        if present.count != files.count { files = present }
    }
}

struct ShelfTab: View {
    @ObservedObject var shelf: ShelfStore
    let choose: () -> Void
    let airDrop: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            if shelf.files.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "tray.and.arrow.down").font(.system(size: 30, weight: .light)).foregroundStyle(Palette.rose)
                    Text("Raf boş").font(.system(size: 17, weight: .semibold))
                    Text("Dosyaları menü çubuğundaki Damla simgesine sürükle.")
                        .foregroundStyle(Palette.muted).multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(Palette.veil(0.22), style: StrokeStyle(lineWidth: 1.5, dash: [7, 6])))
            } else {
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                        ForEach(shelf.files, id: \.self) { url in
                            ShelfItem(url: url) { withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { shelf.remove(url) } }
                                .transition(AnyTransition.scale(scale: 0.7).combined(with: AnyTransition.opacity))
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
            HStack(spacing: 8) {
                PrimaryButton(title: "AirDrop", enabled: !shelf.files.isEmpty, action: airDrop)
                PrimaryButton(title: "Dosya ekle", quiet: true, action: choose)
                PrimaryButton(title: "Boşalt", quiet: true, enabled: !shelf.files.isEmpty) {
                    withAnimation(.easeOut(duration: 0.25)) { shelf.clear() }
                }
            }
        }
        .padding(.top, 10)
        .onAppear { shelf.dropMissing() }
    }
}

private struct ShelfItem: View {
    let url: URL
    let remove: () -> Void
    @State private var hovering = false

    var body: some View {
        VStack(spacing: 6) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 42, height: 42)
            Text(url.lastPathComponent).font(.system(size: 12)).lineLimit(1).truncationMode(.middle)
        }
        .padding(8)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Palette.veil(hovering ? 0.14 : 0.07)))
        .overlay(alignment: .topTrailing) {
            Button(action: remove) {
                Image(systemName: "xmark.circle.fill").font(.system(size: 16)).foregroundStyle(Palette.pearl).padding(6)
            }
            .buttonStyle(PressStyle())
            .opacity(hovering ? 1 : 0.5)
            .accessibilityLabel("Raftan çıkar")
        }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onDrag { NSItemProvider(object: url as NSURL) }
        .help(url.lastPathComponent)
    }
}
