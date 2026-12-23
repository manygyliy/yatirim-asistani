import Foundation

/// Uygulama kapatmadan bellek boşaltır.
/// Kısa süreliğine bellek ister; macOS yer açmak için önbelleği atar ve boşta duran
/// sayfaları sıkıştırır. Sonra alınan belleğin hepsi geri verilir.
/// Mac zorlanmaya başlarsa ya da takas alanı büyürse hemen durur.
/// Bellek zaten zorlanıyorsa geri çevirmez: küçük bir payla yalnızca atılabilir önbelleği boşaltır.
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
        /// Bellek zorlanıyordu ve güvenle boşaltılacak yer çıkmadı; macOS sıkıştırarak idare ediyor.
        case strainedHolding
        case failed
    }

    static let chunk = 64 << 20
    static let swapAllowance: UInt64 = 128 << 20
    /// Zorlanırken takas alanına izin verilen büyüme; normalden azdır.
    static let gentleSwapAllowance: UInt64 = 64 << 20

    var read: () -> Reading?
    var timeLimit: TimeInterval = 10

    /// Boş alan ve önbellek kadar, artı küçük bir pay; toplam belleğin en çok %70'i.
    static func budget(_ r: Reading) -> UInt64 {
        if isStrained(r) {
            // Zorlanırken pay yalnızca atılabilir önbellek kadardır ve küçük tutulur.
            let cap = r.pressure >= 4 ? r.total / 40 : r.total / 20
            return min(r.cached + (r.pressure >= 4 ? 0 : r.free), cap)
        }
        return min(r.free + r.cached + r.total / 20, r.total / 10 * 7)
    }

    static func isStrained(_ r: Reading) -> Bool { r.pressure > 1 }

    static func shouldStop(_ now: Reading, start: Reading) -> Bool {
        if isStrained(start) {
            // Daha da kötüleşirse, kritik olursa ya da takas büyürse durur.
            return now.pressure > start.pressure || now.pressure >= 4 || now.swapUsed > start.swapUsed + gentleSwapAllowance
        }
        return now.pressure > 1 || now.swapUsed > start.swapUsed + swapAllowance
    }

    /// Sonucun "boşaltıldı" sayılması için en az kazanç.
    static func minimumGain(_ start: Reading) -> UInt64 { isStrained(start) ? 32 << 20 : 100 << 20 }

    func run() -> Outcome {
        guard let start = read() else { return .failed }
        let strained = Self.isStrained(start)
        let limit = Self.budget(start)
        if strained && limit < UInt64(Self.chunk) { return .strainedHolding }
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
        if gain >= Self.minimumGain(start) { return .freed(gain) }
        return strained ? .strainedHolding : .nothingToFree
    }
}
