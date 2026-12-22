// Cebim: bir görselin iPhone ekran fotoğrafı olup olmadığına karar verir. Powered by Feridun Akgüngör
import Foundation

enum EkranFotografi {
    /// iPhone ekran çözünürlükleri (dikey, piksel). Ekran fotoğrafları bu boyutlarda olur.
    static let ekranlar: Set<[Int]> = [
        [640, 960], [640, 1136], [750, 1334], [1080, 1920], [1242, 2208],
        [1125, 2436], [828, 1792], [1242, 2688], [1080, 2340], [1170, 2532],
        [1284, 2778], [1179, 2556], [1290, 2796], [1206, 2622], [1320, 2868],
        [1260, 2736], [1242, 2700],
    ]

    static func ekranBoyutu(_ w: Int, _ h: Int) -> Bool {
        ekranlar.contains([min(w, h), max(w, h)])
    }

    /// Ucuz ön eleme: yalnızca bunlar için ayrıntılı bilgi istenir
    static func aday(uzanti: String, genislik: Int, yukseklik: Int) -> Bool {
        if uzanti == "png" { return true }
        if genislik > 0 && yukseklik > 0 { return ekranBoyutu(genislik, yukseklik) }
        return uzanti == "heic" || uzanti == "heif"
    }

    static func sozluk(_ x: Any?) -> [String: Any] {
        if let d = x as? [String: Any] { return d }
        if let d = x as? [AnyHashable: Any] {
            var s: [String: Any] = [:]
            for (k, v) in d { s["\(k)"] = v }
            return s
        }
        return [:]
    }

    /// Ayrıntılı karar.
    /// 1) EXIF yorumunda "Screenshot" yazıyorsa (iPhone bunu ekler) -> evet
    /// 2) Kamera bilgisi (marka, lens, diyafram) varsa -> hayır (normal fotoğraf)
    /// 3) Kamera bilgisi yok ve boyut bir iPhone ekranı boyutundaysa -> evet
    static func karar(metadata: [AnyHashable: Any]?, uzanti: String, genislik: Int, yukseklik: Int) -> Bool {
        let md = sozluk(metadata)
        let exif = sozluk(md["{Exif}"])
        let tiff = sozluk(md["{TIFF}"])
        let yorum = "\(exif["UserComment"] ?? "")" + " " + "\(sozluk(md["{PNG}"])["Description"] ?? "")"
        if yorum.range(of: "screenshot", options: .caseInsensitive) != nil { return true }
        let kamera = ["LensModel", "LensMake", "FNumber", "ExposureTime", "ISOSpeedRatings", "FocalLength"]
        if kamera.contains(where: { exif[$0] != nil }) { return false }
        if let m = tiff["Make"] as? String, !m.trimmingCharacters(in: .whitespaces).isEmpty { return false }
        var w = genislik, h = yukseklik
        if let pw = md["PixelWidth"] as? Int, let ph = md["PixelHeight"] as? Int { w = pw; h = ph }
        return ekranBoyutu(w, h)
    }
}
