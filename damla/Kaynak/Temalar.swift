import Foundation

/// Panelin renk takımı. Renkler #RRGGBB olarak yazılır.
enum Theme: String, CaseIterable {
    case wine, night, emerald, graphite, amethyst, pearl

    struct Hexes {
        let name: String
        let top, bottom: String
        /// Kürenin boş kısmı.
        let well: String
        let ink: String
        /// Dolu düğmenin üstündeki yazı.
        let onInk: String
        let muted: String
        let accent: String
        let cool, warm, hot: [String]
        /// Panel açılırken görünen damlanın rengi.
        let drop: [String]
    }

    var isLight: Bool { self == .pearl }

    var hexes: Hexes {
        switch self {
        case .wine:
            return Hexes(name: "Bordo", top: "#2A1019", bottom: "#1B090F", well: "#150409", ink: "#FBEAE5", onInk: "#5A1224",
                         muted: "#D9BFBE", accent: "#F4C7BA", cool: ["#86ADC4", "#2F5872"], warm: ["#D47F68", "#7A2440"], hot: ["#FF8A66", "#B81F45"], drop: ["#C2536A", "#5A1224"])
        case .night:
            return Hexes(name: "Gece mavisi", top: "#16233F", bottom: "#0B1326", well: "#070D1C", ink: "#EAF0FA", onInk: "#0F1B33",
                         muted: "#A9B8D2", accent: "#F2B48A", cool: ["#86BBEE", "#2A5590"], warm: ["#E3A37C", "#8A4632"], hot: ["#FFA873", "#C2452D"], drop: ["#5A8BD0", "#16233F"])
        case .emerald:
            return Hexes(name: "Zümrüt", top: "#113029", bottom: "#081A16", well: "#04110E", ink: "#EEF6EF", onInk: "#0C2A23",
                         muted: "#A8C2B7", accent: "#E8D2A0", cool: ["#7AD0AE", "#1F6B56"], warm: ["#DCC184", "#7D6330"], hot: ["#F7B86E", "#B5522A"], drop: ["#45A887", "#0C2A23"])
        case .graphite:
            return Hexes(name: "Grafit", top: "#2B2E33", bottom: "#161719", well: "#0D0E10", ink: "#F3F4F6", onInk: "#1E2024",
                         muted: "#B0B5BD", accent: "#BEDAEC", cool: ["#C3D6E3", "#566A7A"], warm: ["#D3A894", "#74503F"], hot: ["#FF8F63", "#C8371F"], drop: ["#8A9099", "#2B2E33"])
        case .amethyst:
            return Hexes(name: "Ametist", top: "#2A1D45", bottom: "#150D25", well: "#0E0719", ink: "#F3ECFC", onInk: "#241539",
                         muted: "#BBAAD6", accent: "#F0B7D4", cool: ["#B09BF0", "#4F3A9A"], warm: ["#DB9CC8", "#7B3A78"], hot: ["#FF93A8", "#B82C62"], drop: ["#9677DC", "#2A1D45"])
        case .pearl:
            return Hexes(name: "İnci", top: "#FCFCFE", bottom: "#E9ECF3", well: "#D9E0EC", ink: "#1B2233", onInk: "#FFFFFF",
                         muted: "#5E687C", accent: "#2860C4", cool: ["#93C6F8", "#2F6FD0"], warm: ["#F5BC94", "#C46A3C"], hot: ["#FF9E7C", "#D93F3F"], drop: ["#FFFFFF", "#BCC9DF"])
        }
    }
}
