import Foundation

// Yalnızca hesap yapan, ekrandan ve sistemden bağımsız parçalar.

/// Uygulamanın o anki bellek ve işlemci kullanımı.
struct AppUsage: Identifiable, Equatable {
    let pid: pid_t
    let name: String
    let bytes: UInt64
    /// Bütün işlemcinin yüzdesi (0-100).
    let cpu: Double
    var id: pid_t { pid }
}

struct MemoryInfo: Equatable {
    var used: UInt64 = 0
    var total: UInt64 = 1
    /// macOS'un kendi baskı değeri: 1 normal, 2 uyarı, 4 kritik.
    var pressure: Int = 1

    var percent: Int { percentage(Double(used), of: Double(total)) }
    var strained: Bool { pressure > 1 }
}

struct DiskInfo: Identifiable, Equatable {
    let id: String
    let name: String
    let free: Int64
    let total: Int64

    var used: Int64 { max(0, total - free) }
    var percent: Int { percentage(Double(used), of: Double(total)) }
}

struct Clip: Identifiable, Equatable {
    let id: UUID
    let text: String
    let date: Date
    var pinned = false
}

func percentage(_ part: Double, of whole: Double) -> Int {
    guard whole > 0, part.isFinite else { return 0 }
    return Int(min(100, max(0, part / whole * 100)).rounded())
}

/// Bellek 1024 tabanlı gösterilir (Etkinlik Monitörü gibi).
func memoryText(_ bytes: UInt64) -> String {
    let gb = Double(bytes) / 1_073_741_824
    if gb >= 0.95 { return decimal(gb) + " GB" }
    return "\(Int((Double(bytes) / 1_048_576).rounded())) MB"
}

/// Disk 1000 tabanlı gösterilir (Finder gibi).
func diskText(_ bytes: Int64) -> String {
    let gb = Double(max(0, bytes)) / 1_000_000_000
    if gb >= 1000 { return decimal(gb / 1000) + " TB" }
    if gb >= 10 { return "\(Int(gb.rounded())) GB" }
    return decimal(gb) + " GB"
}

func decimal(_ value: Double) -> String {
    let text = String(format: "%.1f", value)
    return text.hasSuffix(".0") ? String(text.dropLast(2)) : text.replacingOccurrences(of: ".", with: ",")
}

func agoText(_ date: Date, now: Date) -> String {
    let minutes = Int(max(0, now.timeIntervalSince(date)) / 60)
    if minutes < 1 { return "Az önce" }
    if minutes < 60 { return "\(minutes) dakika önce" }
    if minutes < 1440 { return "\(minutes / 60) saat önce" }
    return "\(minutes / 1440) gün önce"
}

func remainingText(_ end: Date, now: Date) -> String {
    "Kalan: " + minutesText(Int((max(0, end.timeIntervalSince(now)) / 60).rounded(.up)))
}

func minutesText(_ minutes: Int) -> String {
    if minutes < 60 { return "\(minutes) dakika" }
    let rest = minutes % 60
    return "\(minutes / 60) saat" + (rest > 0 ? " \(rest) dakika" : "")
}

/// Yeni metni başa ekler; aynısı varsa yukarı taşır. Sınır, sabitlenmeyenler içindir.
func addingClip(_ text: String, to clips: [Clip], at date: Date, limit: Int = 20) -> [Clip] {
    guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return clips }
    let wasPinned = clips.contains { $0.text == text && $0.pinned }
    let next = [Clip(id: UUID(), text: text, date: date, pinned: wasPinned)] + clips.filter { $0.text != text }
    return arranged(next, limit: limit)
}

/// Sabitlenenler üstte, diğerleri yeniden eskiye.
func arranged(_ clips: [Clip], limit: Int = 20) -> [Clip] {
    let others = clips.filter { !$0.pinned }.sorted { $0.date > $1.date }
    return clips.filter(\.pinned) + others.prefix(limit)
}

func matching(_ clips: [Clip], _ query: String) -> [Clip] {
    let words = query.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !words.isEmpty else { return clips }
    let turkish = Locale(identifier: "tr_TR")
    return clips.filter { $0.text.range(of: words, options: [.caseInsensitive, .diacriticInsensitive], locale: turkish) != nil }
}

struct BatteryInfo: Equatable {
    var percent: Int
    var charging: Bool
    var pluggedIn: Bool
    var minutesLeft: Int?
    var wear: BatteryWear? = nil

    var low: Bool { percent <= 20 && !pluggedIn }
    var detail: String {
        if charging { return "Şarj oluyor" }
        if pluggedIn { return "Prizde" }
        return minutesLeft.map { "Kalan: " + minutesText($0) } ?? "Pilde çalışıyor"
    }
}

/// Saniyedeki bayt.
struct NetworkSpeed: Equatable {
    var down: Double = 0
    var up: Double = 0
}

func speedText(_ bytesPerSecond: Double) -> String {
    let kb = max(0, bytesPerSecond) / 1000
    if kb >= 1000 { return decimal(kb / 1000) + " MB/sn" }
    return "\(Int(kb.rounded())) KB/sn"
}

func clockText(_ seconds: TimeInterval) -> String {
    let s = Int(max(0, seconds).rounded(.up))
    if s >= 3600 && s != 3600 { return String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) }
    return String(format: "%02d:%02d", s / 60, s % 60)
}

struct Track: Equatable {
    var title = ""
    var artist = ""
    /// Çalan uygulama; YouTube Music için tarayıcının adı.
    var source = ""
    var playing = false
}

/// Dört satırı okur: durum, şarkı, sanatçı, uygulama. Sondaki boş satırlar eksik olabilir.
func parseTrack(_ output: String) -> Track? {
    var lines = output.components(separatedBy: "\n")
    guard let state = lines.first, state == "playing" || state == "paused" else { return nil }
    while lines.count < 4 { lines.append("") }
    let title = lines[1].isEmpty ? lines[3] : lines[1]
    guard !title.isEmpty else { return nil }
    return Track(title: title, artist: lines[2], source: lines[3], playing: state == "playing")
}

/// Küçük yüzdeler tek ondalıkla yazılır: %0,4. Yalnızca gerçekten boştaysa %0 görünür.
func percentText(_ value: Double) -> String {
    if value >= 10 { return "%\(Int(value.rounded()))" }
    return "%" + (value > 0 && value < 0.1 ? "0,1" : decimal(max(0, value)))
}

/// Klasördeki dosyaların diskte kapladığı yer. Okunamayan dosyalar atlanır, bağlantılar izlenmez.
func folderSize(_ folder: URL, skipping: URL? = nil) -> Int64 {
    let keys: Set<URLResourceKey> = [.isRegularFileKey, .totalFileAllocatedSizeKey]
    guard let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: Array(keys), options: [],
                                                     errorHandler: { _, _ in true }) else { return 0 }
    let skipped = skipping?.standardizedFileURL.path
    var total: Int64 = 0
    while let file = files.nextObject() as? URL {
        if let skipped, file.standardizedFileURL.path == skipped {
            files.skipDescendants()
            continue
        }
        guard let values = try? file.resourceValues(forKeys: keys), values.isRegularFile == true else { continue }
        total += Int64(values.totalFileAllocatedSize ?? 0)
    }
    return total
}
