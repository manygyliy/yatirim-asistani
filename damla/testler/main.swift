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

exit(failed == 0 ? 0 : 1)
