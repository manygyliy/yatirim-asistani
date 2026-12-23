import AppKit
import Darwin
import IOKit
import IOKit.ps

/// Sistemden okuma yapar. Hiçbir şeyi değiştirmez.
/// Yalnızca `SystemReader.queue` üzerinde kullanılmalı.
final class SystemReader: @unchecked Sendable {
    struct RunningApp {
        let pid: pid_t
        let name: String
        let path: String
    }

    let queue = DispatchQueue(label: "app.damla.olcum", qos: .utility)
    private let host = mach_host_self()
    private var lastTicks: [UInt32]?
    private var lastCPU: [pid_t: UInt64] = [:]
    private var lastSample: UInt64 = 0
    private var lastBytes: [String: (received: UInt32, sent: UInt32)] = [:]
    private var lastWear: BatteryWear?
    private var lastWearAt: UInt64 = 0
    private var lastNetwork = Date.distantPast
    private var lastDisk: (read: UInt64, written: UInt64, at: Date)?

    private typealias ResponsibleFn = @convention(c) (pid_t) -> pid_t
    /// Safari gibi uygulamaların yardımcı süreçlerini sahibine bağlar. Bulunamazsa dosya yolu kullanılır.
    private let responsible: ResponsibleFn? = {
        let handle = UnsafeMutableRawPointer(bitPattern: -2) // RTLD_DEFAULT
        guard let symbol = dlsym(handle, "responsibility_get_pid_responsible_for_pid") else { return nil }
        return unsafeBitCast(symbol, to: ResponsibleFn.self)
    }()

    private func vmStats() -> vm_statistics64? {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &stats) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        return result == KERN_SUCCESS ? stats : nil
    }

    private func pressure() -> Int {
        var level: Int32 = 1
        var size = MemoryLayout<Int32>.size
        return sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0 ? Int(level) : 1
    }

    func sweepReading() -> Sweeper.Reading? {
        guard let stats = vmStats() else { return nil }
        var swap = xsw_usage()
        var size = MemoryLayout<xsw_usage>.size
        guard sysctlbyname("vm.swapusage", &swap, &size, nil, 0) == 0 else { return nil }
        let page = UInt64(getpagesize())
        return Sweeper.Reading(free: UInt64(stats.free_count) * page, cached: UInt64(stats.external_page_count) * page,
                               total: ProcessInfo.processInfo.physicalMemory, pressure: pressure(), swapUsed: swap.xsu_used)
    }

    func sweep() -> Sweeper.Outcome { Sweeper(read: { self.sweepReading() }).run() }

    func memory() -> MemoryInfo? {
        guard let stats = vmStats() else { return nil }
        let app = max(0, Int64(stats.internal_page_count) - Int64(stats.purgeable_count))
        let pages = UInt64(app) + UInt64(stats.wire_count) + UInt64(stats.compressor_page_count)
        let total = ProcessInfo.processInfo.physicalMemory
        return MemoryInfo(used: min(total, pages * UInt64(getpagesize())), total: total, pressure: pressure())
    }

    /// Son okumadan bu yana işlemci yüzdesi. İlk okumada nil.
    func cpu() -> Int? {
        var load = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &load) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        let t = load.cpu_ticks // kullanıcı, sistem, boşta, nice
        let now = [t.0, t.1, t.2, t.3]
        defer { lastTicks = now }
        guard let last = lastTicks else { return nil }
        let delta = zip(now, last).map { Double($0 &- $1) }
        let total = delta.reduce(0, +)
        return total > 0 ? percentage(total - delta[2], of: total) : nil
    }

    func usage(of apps: [RunningApp]) -> [AppUsage] {
        let owners = Dictionary(apps.map { ($0.pid, $0) }, uniquingKeysWith: { first, _ in first })
        let now = mach_absolute_time()
        let elapsed = Double(now &- lastSample) * Double(ProcessInfo.processInfo.activeProcessorCount)
        var bytes: [pid_t: UInt64] = [:]
        var busy: [pid_t: UInt64] = [:]
        var cpuNow: [pid_t: UInt64] = [:]

        for pid in allPids() {
            guard let owner = owner(of: pid, apps: apps, owners: owners) else { continue }
            var info = rusage_info_v4()
            let result = withUnsafeMutablePointer(to: &info) { pointer in
                pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                    proc_pid_rusage(pid, RUSAGE_INFO_V4, $0)
                }
            }
            guard result == 0 else { continue }
            bytes[owner, default: 0] += info.ri_phys_footprint
            let time = info.ri_user_time &+ info.ri_system_time
            cpuNow[pid] = time
            if let before = lastCPU[pid], time > before { busy[owner, default: 0] += time - before }
        }
        let measured = lastSample != 0 && elapsed > 0
        lastCPU = cpuNow
        lastSample = now
        return apps.map { app in
            let cpu = measured ? min(100, Double(busy[app.pid] ?? 0) / elapsed * 100) : 0
            return AppUsage(pid: app.pid, name: app.name, bytes: bytes[app.pid] ?? 0, cpu: cpu)
        }
    }

    /// Masaüstü Mac'lerde nil.
    func battery() -> BatteryInfo? {
        #if ORNEK_PIL
        return BatteryInfo(percent: 76, charging: false, pluggedIn: false, minutesLeft: 312,
                           wear: BatteryWear(health: 91, cycles: 312, cycleLimit: 1000, condition: .normal))
        #else
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in list {
            guard let info = IOPSGetPowerSourceDescription(blob, source)?.takeUnretainedValue() as? [String: Any],
                  info[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let now = info[kIOPSCurrentCapacityKey] as? Int, let full = info[kIOPSMaxCapacityKey] as? Int else { continue }
            let left = info[kIOPSTimeToEmptyKey] as? Int ?? -1
            return BatteryInfo(percent: percentage(Double(now), of: Double(full)),
                               charging: info[kIOPSIsChargingKey] as? Bool ?? false,
                               pluggedIn: info[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue,
                               minutesLeft: left > 0 ? left : nil,
                               wear: wear(source: info))
        }
        return nil
        #endif
    }

    /// Pil sağlığı yavaş değişir; dakikada bir okunur. Yalnızca okur, şifre istemez.
    private func wear(source: [String: Any]) -> BatteryWear? {
        let now = DispatchTime.now().uptimeNanoseconds
        if lastWearAt != 0, now &- lastWearAt < 60_000_000_000 { return lastWear }
        lastWearAt = now
        var smart: [String: Any] = [:]
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        if service != 0 {
            var properties: Unmanaged<CFMutableDictionary>?
            if IORegistryEntryCreateCFProperties(service, &properties, kCFAllocatorDefault, 0) == KERN_SUCCESS,
               let dictionary = properties?.takeRetainedValue() as? [String: Any] {
                smart = dictionary
            }
            IOObjectRelease(service)
        }
        lastWear = batteryWear(smart: smart, source: source)
        return lastWear
    }

    /// Son okumadan bu yana ortalama hız. İlk okumada nil.
    func network() -> NetworkSpeed? {
        var first: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&first) == 0 else { return nil }
        defer { freeifaddrs(first) }
        var bytes: [String: (received: UInt32, sent: UInt32)] = [:]
        var item = first
        while let current = item {
            let entry = current.pointee
            item = entry.ifa_next
            let name = String(cString: entry.ifa_name)
            // Wi-Fi ve kablo "en" ile başlar; VPN iki kez sayılmasın diye diğerleri atlanır.
            guard name.hasPrefix("en"), let address = entry.ifa_addr, address.pointee.sa_family == UInt8(AF_LINK),
                  let data = entry.ifa_data?.assumingMemoryBound(to: if_data.self).pointee else { continue }
            bytes[name] = (data.ifi_ibytes, data.ifi_obytes)
        }
        let now = Date()
        let elapsed = now.timeIntervalSince(lastNetwork)
        defer { lastBytes = bytes; lastNetwork = now }
        guard elapsed > 0.5, elapsed < 10 else { return nil }
        var down = 0.0, up = 0.0
        for (name, value) in bytes {
            guard let last = lastBytes[name] else { continue }
            down += Double(value.received &- last.received)
            up += Double(value.sent &- last.sent)
        }
        return NetworkSpeed(down: down / elapsed, up: up / elapsed)
    }

    /// Bütün disklerin okuma (down) ve yazma (up) hızı. İlk okumada nil.
    func diskSpeed() -> NetworkSpeed? {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOBlockStorageDriver"), &iterator) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(iterator) }
        var read: UInt64 = 0, written: UInt64 = 0
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            guard let property = IORegistryEntryCreateCFProperty(service, "Statistics" as CFString, kCFAllocatorDefault, 0),
                  let values = property.takeRetainedValue() as? [String: Any] else { continue }
            read += (values["Bytes (Read)"] as? NSNumber)?.uint64Value ?? 0
            written += (values["Bytes (Write)"] as? NSNumber)?.uint64Value ?? 0
        }
        let now = Date()
        defer { lastDisk = (read, written, now) }
        // Çıkarılan bir disk toplamı düşürebilir.
        guard let last = lastDisk, read >= last.read, written >= last.written else { return nil }
        let elapsed = now.timeIntervalSince(last.at)
        guard elapsed > 0.5, elapsed < 10 else { return nil }
        return NetworkSpeed(down: Double(read - last.read) / elapsed, up: Double(written - last.written) / elapsed)
    }

    func disks() -> [DiskInfo] {
        let keys: Set<URLResourceKey> = [.volumeNameKey, .volumeTotalCapacityKey, .volumeAvailableCapacityKey,
                                         .volumeAvailableCapacityForImportantUsageKey, .volumeIsLocalKey, .volumeIsReadOnlyKey]
        let urls = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: Array(keys),
                                                         options: [.skipHiddenVolumes]) ?? []
        return urls.compactMap { url in
            guard let v = try? url.resourceValues(forKeys: keys), let total = v.volumeTotalCapacity, total > 0 else { return nil }
            let isRoot = url.path == "/"
            // Ağ diskleri ve salt okunur kurulum imajları gösterilmez.
            if !isRoot && (v.volumeIsLocal != true || v.volumeIsReadOnly == true) { return nil }
            let important = v.volumeAvailableCapacityForImportantUsage ?? 0
            let free = important > 0 ? important : Int64(v.volumeAvailableCapacity ?? 0)
            return DiskInfo(id: url.path, name: v.volumeName ?? url.lastPathComponent, free: free, total: Int64(total))
        }
        .sorted { a, b in a.id == "/" || (b.id != "/" && a.name < b.name) }
    }

    private func allPids() -> [pid_t] {
        let estimate = Int(proc_listallpids(nil, 0))
        guard estimate > 0 else { return [] }
        var pids = [pid_t](repeating: 0, count: estimate + 64)
        let found = Int(proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size)))
        return pids.prefix(max(0, min(found, pids.count))).filter { $0 > 0 }
    }

    private func owner(of pid: pid_t, apps: [RunningApp], owners: [pid_t: RunningApp]) -> pid_t? {
        if owners[pid] != nil { return pid }
        if let parent = responsible?(pid), owners[parent] != nil { return parent }
        var buffer = [CChar](repeating: 0, count: 4096)
        guard proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 else { return nil }
        let path = String(cString: buffer)
        return apps.first { !$0.path.isEmpty && path.hasPrefix($0.path + "/") }?.pid
    }
}
