// Pil sağlığı hesabını örnek değerlerle sınar (test.sh derler ve çalıştırır).
import Foundation

var failed = 0
func check(_ name: String, _ ok: Bool) { print((ok ? "GEÇTİ: " : "KALDI: ") + name); if !ok { failed += 1 } }

// Apple Silicon: MaxCapacity yüzde, gerçek kapasite NominalChargeCapacity.
let silicon = batteryWear(smart: ["DesignCapacity": 4382, "NominalChargeCapacity": 3988, "AppleRawMaxCapacity": 3950,
                                  "MaxCapacity": 100, "CycleCount": 312],
                          source: ["BatteryHealth": "Good"])
check("Apple Silicon sağlık %91", silicon?.health == 91)
check("döngü 312/1000", silicon?.cycleText == "312/1000")
check("durum Normal", silicon?.condition?.text == "Normal")

// Intel: MaxCapacity mAh, tasarım döngü sınırı var.
let intel = batteryWear(smart: ["DesignCapacity": 6669, "MaxCapacity": 5200, "CycleCount": 1103, "DesignCycleCount9C": 1000],
                        source: ["BatteryHealth": "Good", "BatteryHealthCondition": "Service Recommended"])
check("Intel sağlık %78", intel?.health == 78)
check("servis önerilir", intel?.condition == .service && intel?.condition?.fullText == "Servis önerilir")

let failing = batteryWear(smart: [:], source: ["BatteryHealthCondition": "Permanent Battery Failure"])
check("kalıcı arıza: Değiştir", failing?.condition?.text == "Değiştir" && failing?.health == nil)

check("yeni pil %100'ü geçmez", batteryWear(smart: ["DesignCapacity": 4000, "NominalChargeCapacity": 4210], source: [:])?.health == 100)
check("veri yoksa nil", batteryWear(smart: [:], source: [:]) == nil)

// Rahatlat: bellek zaten zorlanıyorken de çalışır, uygulama kapattırmaz.
let gb: UInt64 = 1 << 30, mb: UInt64 = 1 << 20
let calm = Sweeper.Reading(free: 2 * gb, cached: 1 * gb, total: 16 * gb, pressure: 1, swapUsed: 0)
let warn = Sweeper.Reading(free: 200 * mb, cached: 900 * mb, total: 16 * gb, pressure: 2, swapUsed: 3 * gb)
let critical = Sweeper.Reading(free: 50 * mb, cached: 300 * mb, total: 16 * gb, pressure: 4, swapUsed: 6 * gb)
check("rahatken pay eskisi gibi", Sweeper.budget(calm) == 3 * gb + 16 * gb / 20)
check("zorlanırken küçük pay (en çok %5)", Sweeper.budget(warn) == 16 * gb / 20)
check("kritikte yalnız önbellek, en çok %2,5", Sweeper.budget(critical) == 300 * mb)
var worse = warn; worse.pressure = 4
check("zorlanırken kötüleşirse durur", Sweeper.shouldStop(worse, start: warn))
var swapped = warn; swapped.swapUsed += 80 * mb
check("zorlanırken takas büyürse durur", Sweeper.shouldStop(swapped, start: warn))
check("zorlanırken aynı kaldıkça sürer", !Sweeper.shouldStop(warn, start: warn))

var empty = critical; empty.cached = 10 * mb
check("boşaltılacak yer yoksa geri çevirmez, idare ediyor der",
      Sweeper(read: { empty }).run() == .strainedHolding)

var calls = 0
let outcome = Sweeper(read: {
    calls += 1
    var r = warn; r.cached = 128 * mb
    if calls > 3 { r.free += 150 * mb }  // sonda boş alan artmış
    return r
}, timeLimit: 5).run()
if case .freed(let bytes) = outcome { check("zorlanırken boşaltılanı bildirir", bytes == 150 * mb) }
else { check("zorlanırken boşaltılanı bildirir", false) }

// Kaldır: sahte ev klasöründe sahte uygulama ve kalıntılar.
let fm = FileManager.default
let root = fm.temporaryDirectory.appendingPathComponent("damla-kaldir-\(getpid())")
try? fm.removeItem(at: root)
let fakeHome = root.appendingPathComponent("ev")
let lib = fakeHome.appendingPathComponent("Library")
func mk(_ path: String, file: Bool = false) {
    let url = lib.appendingPathComponent(path)
    if file {
        try? fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        fm.createFile(atPath: url.path, contents: Data(repeating: 7, count: 5000))
    } else {
        try? fm.createDirectory(at: url, withIntermediateDirectories: true)
        fm.createFile(atPath: url.appendingPathComponent("veri.bin").path, contents: Data(repeating: 1, count: 9000))
    }
}
let appURL = root.appendingPathComponent("Applications/Ornek Uygulama.app")
try? fm.createDirectory(at: appURL.appendingPathComponent("Contents/MacOS"), withIntermediateDirectories: true)
let plist: [String: Any] = ["CFBundleIdentifier": "com.ornek.uygulama", "CFBundleName": "Ornek Uygulama", "CFBundleShortVersionString": "2.4"]
(plist as NSDictionary).write(to: appURL.appendingPathComponent("Contents/Info.plist"), atomically: true)
let ownPaths = ["Caches/com.ornek.uygulama", "Application Support/Ornek Uygulama", "Containers/com.ornek.uygulama",
                "Containers/com.ornek.uygulama.widget", "Group Containers/TEAM123.com.ornek.uygulama", "WebKit/com.ornek.uygulama",
                "Saved Application State/com.ornek.uygulama.savedState", "Application Scripts/com.ornek.uygulama"]
let ownFiles = ["Preferences/com.ornek.uygulama.plist", "Preferences/ByHost/com.ornek.uygulama.ABC123.plist",
                "LaunchAgents/com.ornek.uygulama.helper.plist", "Logs/DiagnosticReports/Ornek Uygulama_2026-12-26.ips",
                "HTTPStorages/com.ornek.uygulama.binarycookies", "Cookies/com.ornek.uygulama.binarycookies"]
ownPaths.forEach { mk($0) }
ownFiles.forEach { mk($0, file: true) }
// Başkasına ait olanlar: dokunulmamalı.
["Caches/com.ornek.uygulamax", "Application Support/Ornek", "Caches/Google", "Containers/com.baska.uygulama"].forEach { mk($0) }
mk("Preferences/com.baska.plist", file: true)

let fakeApp = AppTarget.read(appURL)
check("uygulama okunur", fakeApp?.bundleID == "com.ornek.uygulama" && fakeApp?.name == "Ornek Uygulama" && fakeApp?.version == "2.4")
if var app = fakeApp {
    app.teamID = "TEAM123"
    let found = LeftoverFinder.find(app, home: fakeHome, systemLibrary: nil)
    let names = Set(found.map { $0.url.lastPathComponent })
    check("uygulama ve 14 kalıntı bulunur (\(found.count))", found.count == 15)
    check("uygulamanın kendisi ilk sırada", found.first?.kind == "Uygulama")
    check("başkasının dosyalarına dokunmaz",
          !names.contains("com.ornek.uygulamax") && !names.contains("Ornek") && !names.contains("Google")
          && !names.contains("com.baska.uygulama") && !names.contains("com.baska.plist"))
    check("boyutlar hesaplanır", found.allSatisfy { $0.bytes > 0 })
    check("hepsi şifresiz taşınabilir", found.allSatisfy(\.writable))

    // Kilitli dosya da Çöp'e gider, geri alınınca yerine döner.
    let locked = lib.appendingPathComponent("Preferences/com.ornek.uygulama.plist")
    try? fm.setAttributes([.immutable: true], ofItemAtPath: locked.path)
    let outcome = Trasher.trash(found.map(\.url))
    check("hepsi Çöp'e taşındı (\(outcome.failed.count) kaldı)", outcome.failed.isEmpty && outcome.moved.count == found.count)
    check("yerlerinde kalmadı", found.allSatisfy { !fm.fileExists(atPath: $0.url.path) })
    check("kalıcı silinmedi, Çöp'te", outcome.moved.allSatisfy { fm.fileExists(atPath: $0.trashed) && $0.trashed.contains(".Trash") })
    check("geri alma hepsini yerine koyar", Trasher.restore(outcome.moved) == 0 && found.allSatisfy { fm.fileExists(atPath: $0.url.path) })
    check("geri alınan uygulama okunur", AppTarget.read(appURL)?.bundleID == "com.ornek.uygulama")
}
check("macOS uygulaması korunur", Protection.isSystem(AppTarget(url: URL(fileURLWithPath: "/System/Applications/Notes.app"),
                                                              name: "Notes", bundleName: nil, bundleID: "com.apple.Notes", version: nil)))
check("Safari korunur", Protection.isSystem(AppTarget(url: URL(fileURLWithPath: "/Applications/Safari.app"),
                                                    name: "Safari", bundleName: nil, bundleID: "com.apple.Safari", version: nil)))
check("Damla kendini silmez", Protection.isSystem(AppTarget(url: URL(fileURLWithPath: "/Applications/Damla.app"),
                                                          name: "Damla", bundleName: nil, bundleID: "app.damla.menubar", version: nil)))
check("sıradan uygulama korunmaz", fakeApp.map { !Protection.isSystem($0) } ?? false)
try? fm.removeItem(at: root)

exit(failed == 0 ? 0 : 1)
