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

exit(failed == 0 ? 0 : 1)
