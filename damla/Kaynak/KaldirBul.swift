import Foundation

/// Kaldırılacak bir uygulama, eklenti ya da widget paketi.
struct AppTarget: Hashable {
    let url: URL
    /// Dosya adı, uzantısız (listede görünen ad).
    let name: String
    let bundleName: String?
    let bundleID: String?
    let version: String?
    var teamID: String? = nil
    var groups: [String] = []

    /// Paketin Info.plist'ini okur. Okunamazsa nil.
    static func read(_ url: URL) -> AppTarget? {
        let candidates = [url.appendingPathComponent("Contents/Info.plist"), url.appendingPathComponent("Info.plist")]
        guard let info = candidates.lazy.compactMap({ NSDictionary(contentsOf: $0) as? [String: Any] }).first else { return nil }
        let id = info["CFBundleIdentifier"] as? String
        let bundleName = (info["CFBundleDisplayName"] as? String) ?? (info["CFBundleName"] as? String)
        let version = (info["CFBundleShortVersionString"] as? String) ?? (info["CFBundleVersion"] as? String)
        return AppTarget(url: url, name: url.deletingPathExtension().lastPathComponent, bundleName: bundleName,
                         bundleID: id?.isEmpty == false ? id : nil, version: version)
    }
}

/// Uygulamanın kendisi ya da geride bıraktığı bir dosya.
struct Leftover: Identifiable, Hashable {
    let url: URL
    let kind: String
    var bytes: UInt64
    /// Yönetici şifresi gerekmeden Çöp'e taşınabilir mi?
    let writable: Bool
    var id: String { url.path }
}

/// Çöp'e taşınan bir öğe; geri alma bununla yapılır.
struct TrashRecord: Codable, Hashable {
    let original: String
    let trashed: String
}

enum LeftoverFinder {
    struct Place {
        let folder: String
        let kind: String
        /// Uygulamanın adıyla da eşleşsin mi (yalnızca tam ad).
        let byName: Bool
    }

    /// Kullanıcı kitaplığında bakılan yerler (Pearcleaner ve AppCleaner'ın baktığı yerlere benzer).
    static let userPlaces: [Place] = [
        Place(folder: "Application Support", kind: "Destek dosyaları", byName: true),
        Place(folder: "Caches", kind: "Önbellek", byName: true),
        Place(folder: "Caches/com.apple.nsurlsessiond/Downloads", kind: "Yarım indirmeler", byName: false),
        Place(folder: "Preferences", kind: "Tercihler", byName: false),
        Place(folder: "Preferences/ByHost", kind: "Tercihler", byName: false),
        Place(folder: "Containers", kind: "Kapsayıcı", byName: false),
        Place(folder: "Group Containers", kind: "Grup kapsayıcısı", byName: false),
        Place(folder: "Application Scripts", kind: "Application Scripts", byName: false),
        Place(folder: "Saved Application State", kind: "Kayıtlı durum", byName: false),
        Place(folder: "LaunchAgents", kind: "Başlangıç öğesi", byName: false),
        Place(folder: "Logs", kind: "Kayıtlar", byName: true),
        Place(folder: "Logs/DiagnosticReports", kind: "Çökme raporu", byName: false),
        Place(folder: "Cookies", kind: "Çerezler", byName: false),
        Place(folder: "HTTPStorages", kind: "Çerezler", byName: false),
        Place(folder: "WebKit", kind: "WebKit verisi", byName: false),
        Place(folder: "Internet Plug-Ins", kind: "Eklenti", byName: false),
        Place(folder: "PreferencePanes", kind: "Tercih paneli", byName: true),
        Place(folder: "Services", kind: "Servis", byName: true),
        Place(folder: "Application Support/CrashReporter", kind: "Çökme raporu", byName: false),
    ]

    /// /Library altında bakılan yerler. Çoğu yönetici izni ister; onlar listelenir ama seçilemez.
    static let systemPlaces: [Place] = [
        Place(folder: "Application Support", kind: "Destek dosyaları (sistem)", byName: true),
        Place(folder: "Caches", kind: "Önbellek (sistem)", byName: false),
        Place(folder: "Preferences", kind: "Tercihler (sistem)", byName: false),
        Place(folder: "LaunchAgents", kind: "Başlangıç öğesi (sistem)", byName: false),
        Place(folder: "LaunchDaemons", kind: "Arka plan servisi (sistem)", byName: false),
        Place(folder: "PrivilegedHelperTools", kind: "Yardımcı araç (sistem)", byName: false),
        Place(folder: "Logs", kind: "Kayıtlar (sistem)", byName: true),
    ]

    /// Tek başına anlamı olmayan, başka uygulamalarla paylaşılan klasör adları.
    static let generic: Set<String> = ["apple", "google", "microsoft", "adobe", "cache", "caches", "logs", "data", "common",
                                       "shared", "default", "app", "application", "helper", "updater", "update", "tmp",
                                       "temp", "crashreporter", "diagnosticreports", "com.apple"]

    /// Uygulamanın kendisini ve kalıntılarını bulur. Hiçbir şeyi değiştirmez.
    static func find(_ app: AppTarget, home: URL, systemLibrary: URL? = URL(fileURLWithPath: "/Library"),
                     includeApp: Bool = true, fm: FileManager = .default) -> [Leftover] {
        var found: [Leftover] = []
        var seen = Set<String>()
        func add(_ url: URL, _ kind: String) {
            let path = url.standardizedFileURL.path
            guard !seen.contains(path), !path.hasPrefix("/System/") else { return }
            // Bulunanın içindeki bir şeyi ayrıca ekleme.
            if seen.contains(where: { path.hasPrefix($0 + "/") }) { return }
            seen.insert(path)
            found.append(Leftover(url: url, kind: kind, bytes: size(of: url, fm: fm), writable: fm.isDeletableFile(atPath: path)))
        }
        if includeApp, fm.fileExists(atPath: app.url.path) { add(app.url, "Uygulama") }
        let library = home.appendingPathComponent("Library")
        for place in userPlaces { scan(library.appendingPathComponent(place.folder), place, app, fm: fm).forEach { add($0, place.kind) } }
        if let systemLibrary {
            for place in systemPlaces { scan(systemLibrary.appendingPathComponent(place.folder), place, app, fm: fm).forEach { add($0, place.kind) } }
        }
        return found
    }

    /// Bir klasörde bu uygulamaya ait girdileri bulur.
    static func scan(_ folder: URL, _ place: Place, _ app: AppTarget, fm: FileManager) -> [URL] {
        guard let names = try? fm.contentsOfDirectory(atPath: folder.path) else { return [] }
        return names.filter { !$0.hasPrefix(".") && matches($0, place, app) }.sorted().map { folder.appendingPathComponent($0) }
    }

    static func matches(_ entry: String, _ place: Place, _ app: AppTarget) -> Bool {
        let name = entry.lowercased()
        if let raw = app.bundleID?.lowercased(), raw.count >= 5, !generic.contains(raw) {
            if name == raw || name.hasPrefix(raw + ".") || name.hasPrefix(raw + "_") { return true }
            if place.folder == "Group Containers" {
                if app.groups.contains(where: { $0.lowercased() == name }) || name.hasSuffix("." + raw) { return true }
                if let team = app.teamID?.lowercased(), name == team + "." + raw { return true }
            }
        } else if place.folder == "Group Containers", app.groups.contains(where: { $0.lowercased() == name }) {
            return true
        }
        let names = appNames(app)
        if place.folder.hasSuffix("DiagnosticReports") || place.folder.hasSuffix("CrashReporter") {
            return names.contains { name.hasPrefix($0 + "_") || name.hasPrefix($0 + "-") }
        }
        guard place.byName else { return false }
        let stem = (name as NSString).deletingPathExtension
        return names.contains(name) || names.contains(stem)
    }

    /// Adla eşleşmede kullanılan, yeterince özel adlar.
    static func appNames(_ app: AppTarget) -> Set<String> {
        var names = Set<String>()
        for raw in [app.name, app.bundleName].compactMap({ $0?.lowercased() }) {
            for form in [raw, raw.replacingOccurrences(of: " ", with: ""), raw.replacingOccurrences(of: " ", with: "-")]
            where form.count >= 3 && !generic.contains(form) {
                names.insert(form)
            }
        }
        return names
    }

    /// Diskte kapladığı yer.
    static func size(of url: URL, fm: FileManager = .default) -> UInt64 {
        let keys: [URLResourceKey] = [.totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .isDirectoryKey, .isPackageKey]
        guard let values = try? url.resourceValues(forKeys: Set(keys)) else { return 0 }
        if values.isDirectory != true {
            return UInt64(values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? 0)
        }
        var total: UInt64 = 0
        let walker = fm.enumerator(at: url, includingPropertiesForKeys: keys, options: [], errorHandler: { _, _ in true })
        while let item = walker?.nextObject() as? URL {
            let v = try? item.resourceValues(forKeys: [.totalFileAllocatedSizeKey, .fileAllocatedSizeKey])
            total += UInt64(v?.totalFileAllocatedSize ?? v?.fileAllocatedSize ?? 0)
        }
        return total
    }
}

/// Uygulamalar ve kalıntılar yalnızca Çöp'e taşınır; kalıcı silme yoktur.
enum Trasher {
    struct Outcome {
        var moved: [TrashRecord] = []
        var failed: [URL] = []
    }

    static func trash(_ urls: [URL], fm: FileManager = .default) -> Outcome {
        var outcome = Outcome()
        for url in urls {
            unlock(url, fm: fm)
            var result: NSURL?
            do {
                try fm.trashItem(at: url, resultingItemURL: &result)
                if let result = result as URL? {
                    outcome.moved.append(TrashRecord(original: url.path, trashed: result.path))
                }
            } catch {
                outcome.failed.append(url)
            }
        }
        return outcome
    }

    /// Kilitli (Finder'da "Kilitli" işaretli) dosyaların kilidini açar. Yalnızca kullanıcı kilidi; şifre istemez.
    static func unlock(_ url: URL, fm: FileManager = .default) {
        func open(_ path: String) {
            guard let attributes = try? fm.attributesOfItem(atPath: path),
                  (attributes[.immutable] as? Bool) == true else { return }
            try? fm.setAttributes([.immutable: false], ofItemAtPath: path)
        }
        open(url.path)
        guard let walker = fm.enumerator(atPath: url.path) else { return }
        var count = 0
        while let item = walker.nextObject() as? String, count < 20_000 {
            count += 1
            open(url.appendingPathComponent(item).path)
        }
    }

    /// Çöp'teki öğeleri eski yerlerine koyar. Geri konamayanların sayısını döner.
    static func restore(_ records: [TrashRecord], fm: FileManager = .default) -> Int {
        var failed = 0
        for record in records {
            guard fm.fileExists(atPath: record.trashed), !fm.fileExists(atPath: record.original) else { failed += 1; continue }
            let parent = (record.original as NSString).deletingLastPathComponent
            do {
                try fm.createDirectory(atPath: parent, withIntermediateDirectories: true)
                try fm.moveItem(atPath: record.trashed, toPath: record.original)
            } catch {
                failed += 1
            }
        }
        return failed
    }
}

enum Protection {
    /// macOS'un parçası olan, hiçbir zaman kaldırılmayan uygulamalar.
    static let builtIn: Set<String> = ["com.apple.safari", "com.apple.finder", "com.apple.systempreferences",
                                       "com.apple.appstore", "app.damla.menubar"]

    static func isSystem(_ app: AppTarget) -> Bool {
        let path = app.url.resolvingSymlinksInPath().path
        if path.hasPrefix("/System/") { return true }
        if let id = app.bundleID?.lowercased(), builtIn.contains(id) { return true }
        return false
    }
}
