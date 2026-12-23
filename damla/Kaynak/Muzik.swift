import AppKit
import Combine

/// O an çalan her şeyi yönetir: YouTube Music (tarayıcıda), Spotify, Apple Music ve diğerleri.
///
/// macOS'un "Şu An Çalan" bilgisi osascript üzerinden okunur; uygulamalar buna doğrudan erişemez.
/// Bu yol eski macOS'ta yoksa yalnızca Spotify ve Apple Music, AppleScript ile yönetilir.
final class MusicStore: ObservableObject {
    enum Player: String, CaseIterable {
        case spotify = "com.spotify.client", music = "com.apple.Music"
        var name: String { self == .spotify ? "Spotify" : "Müzik" }
        var isRunning: Bool { !NSRunningApplication.runningApplications(withBundleIdentifier: rawValue).isEmpty }
        var url: URL? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: rawValue) }
    }

    enum Command {
        case toggle, next, previous
        /// macOS'un ortam komutu numarası.
        var number: String { self == .toggle ? "2" : self == .next ? "4" : "5" }
        var words: String { self == .toggle ? "playpause" : self == .next ? "next track" : "previous track" }
    }

    @Published private(set) var track: Track?
    @Published private(set) var needsPermission = false
    /// Müzik sekmesi bir kez açılmadan hiçbir şey okunmaz; izin penceresi habersiz çıkmaz.
    private var enabled = UserDefaults.standard.bool(forKey: "muzikAcik")

    private let queue = DispatchQueue(label: "app.damla.muzik", qos: .userInitiated)
    private var busy = false
    /// Yalnızca eski macOS yolunda dolar.
    private var fallback: Player?

    func enable() {
        enabled = true
        UserDefaults.standard.set(true, forKey: "muzikAcik")
        refresh()
    }

    func refresh() {
        guard enabled, !busy else { return }
        busy = true
        let running = Player.allCases.filter(\.isRunning)
        queue.async { [weak self] in
            var track: Track?
            var player: Player?
            var denied = false
            let system = Self.run(["-l", "JavaScript", "-e", Self.systemScript, "oku"])
            if system.succeeded {
                track = parseTrack(system.output)
            } else {
                for candidate in running {
                    let result = Self.run(["-e", Self.readScript(candidate)])
                    denied = denied || result.error.contains("-1743")
                    guard let found = parseTrack(result.output), track == nil || found.playing else { continue }
                    track = found
                    player = candidate
                    if found.playing { break }
                }
            }
            let result = (track, player, denied && track == nil)
            DispatchQueue.main.async {
                guard let self else { return }
                self.busy = false
                self.fallback = result.1
                if self.track != result.0 { self.track = result.0 }
                if self.needsPermission != result.2 { self.needsPermission = result.2 }
            }
        }
    }

    func send(_ command: Command) {
        guard track != nil else { return }
        if command == .toggle { track?.playing.toggle() }
        let player = fallback
        queue.async { [weak self] in
            if let player {
                _ = Self.run(["-e", "tell application id \"\(player.rawValue)\" to \(command.words)"])
            } else {
                _ = Self.run(["-l", "JavaScript", "-e", Self.systemScript, command.number])
            }
            Thread.sleep(forTimeInterval: 0.3)
            DispatchQueue.main.async { self?.refresh() }
        }
    }

    func open(_ player: Player) {
        guard let url = player.url else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    func openYouTube() {
        if let url = URL(string: "https://music.youtube.com") { NSWorkspace.shared.open(url) }
    }

    /// "oku" dört satır yazar: durum, başlık, sanatçı, uygulama. Bir sayı verilirse o komutu gönderir.
    private static let systemScript = """
    ObjC.import('Foundation');
    ObjC.import('AppKit');
    function run(argv) {
        const kit = $.NSBundle.bundleWithPath('/System/Library/PrivateFrameworks/MediaRemote.framework');
        if (kit.isNil() || !kit.load) throw new Error('MediaRemote');
        const now = $.NSClassFromString('MRNowPlayingRequest');
        if (now.isNil()) throw new Error('MRNowPlayingRequest');
        const path = now.localNowPlayingPlayerPath;
        if (path === undefined) throw new Error('localNowPlayingPlayerPath');
        if (path.isNil() || path.client.isNil()) return 'none';
        if (argv[0] !== 'oku') {
            ObjC.bindFunction('MRMediaRemoteSendCommand', ['bool', ['int', 'id']]);
            $.MRMediaRemoteSendCommand(Number(argv[0]), $());
            // Hemen çıkılırsa komut ulaşmaz.
            $.NSRunLoop.currentRunLoop.runUntilDate($.NSDate.dateWithTimeIntervalSinceNow(0.4));
            return 'sent';
        }
        const item = now.localNowPlayingItem;
        const info = item.isNil() ? null : item.nowPlayingInfo;
        const read = (key) => {
            if (info === null || info.isNil()) return '';
            const value = info.objectForKey('kMRMediaRemoteNowPlayingInfo' + key);
            return value.isNil() ? '' : String(ObjC.unwrap(value.description)).replace(/\\s+/g, ' ');
        };
        const app = $.NSRunningApplication.runningApplicationWithProcessIdentifier(path.client.processIdentifier);
        const name = app.isNil() || app.localizedName.isNil() ? '' : ObjC.unwrap(app.localizedName);
        return [now.localIsPlaying ? 'playing' : 'paused', read('Title'), read('Artist'), name].join('\\n');
    }
    """

    private static func readScript(_ player: Player) -> String {
        """
        tell application id "\(player.rawValue)"
            if player state is playing then
                set s to "playing"
            else if player state is paused then
                set s to "paused"
            else
                return "stopped"
            end if
            return s & linefeed & (name of current track) & linefeed & (artist of current track) & linefeed & "\(player.name)"
        end tell
        """
    }

    private static func run(_ arguments: [String]) -> (output: String, error: String, succeeded: Bool) {
        let process = Process()
        let output = Pipe(), errors = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = arguments
        process.standardOutput = output
        process.standardError = errors
        do { try process.run() } catch { return ("", "", false) }
        let text = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        let error = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        return (text.trimmingCharacters(in: .newlines), error, process.terminationStatus == 0)
    }
}
