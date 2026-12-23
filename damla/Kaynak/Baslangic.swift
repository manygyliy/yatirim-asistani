import Combine
import Foundation
import ServiceManagement

/// Mac açılınca Damla'yı başlatma ayarı (Sistem Ayarları > Genel > Giriş Öğeleri).
final class LoginItem: ObservableObject {
    static let shared = LoginItem()

    @Published private(set) var isOn = false
    private let key = "MacAcilincaBaslat"
    private var service: SMAppService { SMAppService.mainApp }

    /// Kullanıcı kapatmadıysa kaydeder. Sistem Ayarları'ndan kapatılmışsa dokunmaz.
    func prepare() {
        let wanted = UserDefaults.standard.object(forKey: key) as? Bool ?? true
        if wanted, service.status != .enabled, service.status != .requiresApproval { try? service.register() }
        refresh()
    }

    func refresh() { isOn = service.status == .enabled }

    func toggle() {
        if service.status == .requiresApproval {
            // Sistem Ayarları'nda kapatılmış: yalnızca oradan açılabilir.
            SMAppService.openSystemSettingsLoginItems()
            return
        }
        let turnOn = service.status != .enabled
        do {
            if turnOn { try service.register() } else { try service.unregister() }
            UserDefaults.standard.set(turnOn, forKey: key)
        } catch {
            NSLog("Damla: giriş öğesi değiştirilemedi: %@", error.localizedDescription)
        }
        refresh()
        if turnOn && !isOn { SMAppService.openSystemSettingsLoginItems() }
    }
}
