import Foundation

/// Pilin yıpranması: fabrika kapasitesine göre sağlık, şarj döngüsü ve Apple'ın verdiği durum.
struct BatteryWear: Equatable {
    enum Condition: Equatable {
        case normal, service, replace

        var text: String {
            switch self {
            case .normal: return "Normal"
            case .service: return "Servis"
            case .replace: return "Değiştir"
            }
        }
        var fullText: String {
            switch self {
            case .normal: return "Pil durumu normal"
            case .service: return "Servis önerilir"
            case .replace: return "Pil değiştirilmeli"
            }
        }
    }

    var health: Int?
    var cycles: Int?
    var cycleLimit: Int = 1000
    var condition: Condition?

    var cycleText: String? { cycles.map { "\($0)/\(cycleLimit)" } }
}

/// `smart`: AppleSmartBattery kayıt özellikleri. `source`: IOPowerSources pil açıklaması.
/// Hiçbiri okunamazsa nil.
func batteryWear(smart: [String: Any], source: [String: Any]) -> BatteryWear? {
    func number(_ key: String) -> Int? {
        if let value = smart[key] as? Int { return value }
        if let value = smart[key] as? NSNumber { return value.intValue }
        return nil
    }

    var health: Int?
    if let design = number("DesignCapacity"), design > 0 {
        // Apple Silicon'da MaxCapacity yüzde döner; gerçek mAh bu alanlardadır.
        let candidates = [number("NominalChargeCapacity"), number("AppleRawMaxCapacity"),
                          number("MaxCapacity").flatMap { $0 > 100 ? $0 : nil }]
        if let capacity = candidates.compactMap({ $0 }).first(where: { $0 > 0 }) {
            health = min(100, Int((Double(capacity) / Double(design) * 100).rounded()))
        }
    }

    let cycles = number("CycleCount").flatMap { $0 >= 0 ? $0 : nil }
    let limit = number("DesignCycleCount9C").flatMap { (100...5000).contains($0) ? $0 : nil } ?? 1000

    var condition: BatteryWear.Condition?
    if let problem = source["BatteryHealthCondition"] as? String, !problem.isEmpty {
        condition = problem.localizedCaseInsensitiveContains("permanent") ? .replace : .service
    } else if let state = source["BatteryHealth"] as? String, !state.isEmpty {
        condition = state == "Good" ? .normal : .service
    }

    if health == nil && cycles == nil && condition == nil { return nil }
    return BatteryWear(health: health, cycles: cycles, cycleLimit: limit, condition: condition)
}
