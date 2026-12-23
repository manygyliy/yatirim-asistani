import SwiftUI

/// Sıvı damla: simgeden sarkar, gövdesi dolar ve panele dönüşür. Kapanırken aynı yolu geri izler.
/// `progress` 0 iken simgenin altında küçük damla, 1 iken panelin tamamıdır.
struct DropShape: Shape {
    var progress: Double
    /// Menü çubuğundaki simgenin yatay yeri; panel genişliğine oranla (0-1).
    var anchor: CGFloat

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        /// Verilen aralıkta yumuşak başlayıp yumuşak biten 0-1 geçişi.
        func ease(_ from: Double, _ to: Double) -> CGFloat {
            let t = min(1, max(0, (progress - from) / (to - from)))
            return CGFloat(t * t * (3 - 2 * t))
        }
        func mix(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat { a + (b - a) * t }

        // Önce boy uzar, sonra gövde şişer, en son simgeye bağlı boyun açılır.
        let long = ease(0, 0.8), wide = ease(0.1, 0.92), neck = ease(0.28, 1)
        let corner: CGFloat = 24
        let icon = rect.minX + rect.width * anchor
        let height = mix(10, rect.height, long)
        let top = mix(4, rect.width / 2, neck)
        let bottom = mix(5, rect.width / 2, wide)
        let topX = mix(icon, rect.midX, neck)
        let bottomX = mix(icon, rect.midX, wide)
        let topCorner = min(corner, top, height / 2)
        let bottomCorner = mix(min(bottom, height / 2), min(corner, bottom, height / 2), ease(0.35, 1))

        let y0 = rect.minY, y1 = rect.minY + height
        let sideTop = y0 + topCorner, sideBottom = y1 - bottomCorner
        let middle = (sideTop + sideBottom) / 2
        let k: CGFloat = 0.5523
        let left = topX - top, right = topX + top
        let bodyLeft = bottomX - bottom, bodyRight = bottomX + bottom

        var path = Path()
        path.move(to: CGPoint(x: left + topCorner, y: y0))
        path.addLine(to: CGPoint(x: right - topCorner, y: y0))
        path.addCurve(to: CGPoint(x: right, y: sideTop),
                      control1: CGPoint(x: right - topCorner * (1 - k), y: y0),
                      control2: CGPoint(x: right, y: sideTop - topCorner * k))
        path.addCurve(to: CGPoint(x: bodyRight, y: sideBottom),
                      control1: CGPoint(x: right, y: middle), control2: CGPoint(x: bodyRight, y: middle))
        path.addCurve(to: CGPoint(x: bodyRight - bottomCorner, y: y1),
                      control1: CGPoint(x: bodyRight, y: sideBottom + bottomCorner * k),
                      control2: CGPoint(x: bodyRight - bottomCorner * (1 - k), y: y1))
        path.addLine(to: CGPoint(x: bodyLeft + bottomCorner, y: y1))
        path.addCurve(to: CGPoint(x: bodyLeft, y: sideBottom),
                      control1: CGPoint(x: bodyLeft + bottomCorner * (1 - k), y: y1),
                      control2: CGPoint(x: bodyLeft, y: sideBottom + bottomCorner * k))
        path.addCurve(to: CGPoint(x: left, y: sideTop),
                      control1: CGPoint(x: bodyLeft, y: middle), control2: CGPoint(x: left, y: middle))
        path.addCurve(to: CGPoint(x: left + topCorner, y: y0),
                      control1: CGPoint(x: left, y: sideTop - topCorner * k),
                      control2: CGPoint(x: left + topCorner * (1 - k), y: y0))
        path.closeSubpath()
        return path
    }
}

/// Paneli damla şekliyle keser. Damla seçili temanın renginde başlar, büyürken içindekiler belirir.
struct DropReveal: ViewModifier, Animatable {
    #if ORNEK_PIL
    /// Testte açılışın ara karesini yakalamak için yavaşlatılabilir.
    static var opening: Animation {
        UserDefaults.standard.bool(forKey: "ornekYavas") ? .linear(duration: 6) : .spring(response: 0.62, dampingFraction: 0.74)
    }
    #else
    static let opening = Animation.spring(response: 0.62, dampingFraction: 0.74)
    #endif
    static let closing = Animation.timingCurve(0.4, 0, 0.8, 0.75, duration: closingTime)
    static let closingTime = 0.42

    var progress: Double
    var anchor: CGFloat

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let shape = DropShape(progress: progress, anchor: anchor)
        let clear = min(1, max(0, (progress - 0.45) / 0.45))
        // Yay 1'i aşınca panel hafifçe esner; sıvının ağırlığı böyle hissedilir.
        let stretch = CGFloat(max(0, progress - 1))
        let border = LinearGradient(colors: [.white.opacity(0.34), .white.opacity(0.1)], startPoint: .top, endPoint: .bottom)
        return content
            .offset(y: CGFloat(1 - clear) * -16)
            .overlay {
                LinearGradient(colors: Palette.drop, startPoint: .top, endPoint: .bottom)
                    .opacity(1 - clear)
                    .allowsHitTesting(false)
            }
            .overlay { shape.stroke(border, lineWidth: 2).allowsHitTesting(false) }
            .clipShape(shape)
            // Gölge yalnızca şekilden çizilir; içerikten çizmek animasyonu ağırlaştırır.
            .background { shape.fill(Palette.panelBottom).shadow(color: .black.opacity(0.45), radius: 18, y: 10) }
            .scaleEffect(x: 1 + stretch * 0.35, y: 1 + stretch * 0.9, anchor: UnitPoint(x: anchor, y: 0))
            .opacity(min(1, max(0, progress / 0.06)))
    }
}

/// Ekran geçişi: eski ekran kayıp giderken yenisi hemen ardından gelir; arada boşluk kalmaz.
struct SlidePage: ViewModifier, Animatable {
    static let motion = Animation.timingCurve(0.2, 0.85, 0.3, 1, duration: 0.26)

    /// 0 yerinde, 1 tamamen dışarıda.
    var away: Double
    let entering: Bool
    /// Yön çizim anında okunur; giden ekran da son dokunuşun yönünü bilsin.
    let model: DamlaModel

    var animatableData: Double {
        get { away }
        set { away = newValue }
    }

    func body(content: Content) -> some View {
        let side: CGFloat = model.movesForward == entering ? 1 : -1
        return content
            .offset(x: CGFloat(away) * RootView.width * side)
    }
}
