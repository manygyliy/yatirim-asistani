import Foundation

/// Uygulama kapatmadan bellek boşaltır.
/// Kısa süreliğine bellek ister; macOS yer açmak için önbelleği atar ve boşta duran
/// sayfaları sıkıştırır. Sonra alınan belleğin hepsi geri verilir.
/// Mac zorlanmaya başlarsa ya da takas alanı büyürse hemen durur.
struct Sweeper {
    struct Reading {
        var free: UInt64
        /// Atılabilir dosya önbelleği.
        var cached: UInt64
        var total: UInt64
        var pressure: Int
        var swapUsed: UInt64
    }

    enum Outcome: Equatable {
        case freed(UInt64)
        case nothingToFree
        case alreadyStrained
        case failed
    }

    static let chunk = 64 << 20
    static let swapAllowance: UInt64 = 128 << 20

    var read: () -> Reading?
    var timeLimit: TimeInterval = 10

    /// Boş alan ve önbellek kadar, artı küçük bir pay; toplam belleğin en çok %70'i.
    static func budget(_ r: Reading) -> UInt64 {
        min(r.free + r.cached + r.total / 20, r.total / 10 * 7)
    }

    static func shouldStop(_ now: Reading, start: Reading) -> Bool {
        now.pressure > 1 || now.swapUsed > start.swapUsed + swapAllowance
    }

    func run() -> Outcome {
        guard let start = read() else { return .failed }
        guard start.pressure <= 1 else { return .alreadyStrained }
        let limit = Self.budget(start)
        let deadline = Date().addingTimeInterval(timeLimit)
        var chunks: [UnsafeMutableRawPointer] = []
        var taken: UInt64 = 0
        var seed: UInt64 = 0x9E37_79B9_7F4A_7C15

        while taken + UInt64(Self.chunk) <= limit, Date() < deadline {
            guard let memory = mmap(nil, Self.chunk, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANON, -1, 0),
                  memory != MAP_FAILED else { break }
            chunks.append(memory)
            // Sıkıştırılamasın diye rastgele değerlerle doldurulur.
            let words = memory.assumingMemoryBound(to: UInt64.self)
            for i in 0..<(Self.chunk / 8) {
                seed ^= seed << 13; seed ^= seed >> 7; seed ^= seed << 17
                words[i] = seed
            }
            taken += UInt64(Self.chunk)
            guard let now = read(), !Self.shouldStop(now, start: start) else { break }
        }
        chunks.forEach { munmap($0, Self.chunk) }
        usleep(400_000)
        guard let end = read() else { return .failed }
        let gain = end.free > start.free ? end.free - start.free : 0
        return gain >= 100 << 20 ? .freed(gain) : .nothingToFree
    }
}
