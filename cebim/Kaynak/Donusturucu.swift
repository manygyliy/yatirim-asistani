// Cebim: telefondan inen dosyayı hedef klasöre yerleştirir. Fotoğraflar JPG olur, videolar olduğu gibi kalır.
// Powered by Feridun Akgüngör
import Cocoa
import ImageIO
import UniformTypeIdentifiers

enum Donusturucu {
    /// Yüksek kalite JPG (küçültme yok, boyut aynı kalır)
    static let kalite = 0.95

    enum Hata: LocalizedError {
        case acilamadi, yazilamadi
        var errorDescription: String? {
            switch self {
            case .acilamadi: return "görsel açılamadı"
            case .yazilamadi: return "JPG yazılamadı (klasöre yazma izni olmayabilir)"
            }
        }
    }

    static func gorselMi(_ url: URL) -> Bool {
        if let t = UTType(filenameExtension: url.pathExtension) {
            if t.conforms(to: .movie) || t.conforms(to: .video) { return false }
            if t.conforms(to: .image) { return true }
        }
        if let src = CGImageSourceCreateWithURL(url as CFURL, nil) { return CGImageSourceGetCount(src) > 0 }
        return false
    }

    /// Kaynak dosyayı (geçici klasördeki) hedef klasöre koyar ve son dosyanın yerini döndürür.
    static func yerlestir(_ kaynak: URL, hedefKlasor: URL, tarih: Date?) throws -> URL {
        let fm = FileManager.default
        try fm.createDirectory(at: hedefKlasor, withIntermediateDirectories: true)
        let uz = kaynak.pathExtension.lowercased()
        let sonuc: URL
        if uz == "jpg" || uz == "jpeg" || !gorselMi(kaynak) {
            // Zaten JPG ya da video: olduğu gibi taşı (yeniden sıkıştırma yok)
            sonuc = benzersiz(hedefKlasor.appendingPathComponent(kaynak.lastPathComponent))
            try fm.moveItem(at: kaynak, to: sonuc)
        } else {
            let ad = kaynak.deletingPathExtension().lastPathComponent + ".jpg"
            sonuc = benzersiz(hedefKlasor.appendingPathComponent(ad))
            try jpgYap(kaynak, sonuc)
            try? fm.removeItem(at: kaynak)
        }
        if let t = tarih { try? fm.setAttributes([.creationDate: t, .modificationDate: t], ofItemAtPath: sonuc.path) }
        return sonuc
    }

    /// Görseli JPG olarak yazar; EXIF, konum, tarih ve döndürme bilgisi korunur.
    static func jpgYap(_ kaynak: URL, _ hedef: URL) throws {
        guard let src = CGImageSourceCreateWithURL(kaynak as CFURL, nil), CGImageSourceGetCount(src) > 0 else { throw Hata.acilamadi }
        let i = CGImageSourceGetPrimaryImageIndex(src)
        guard let dst = CGImageDestinationCreateWithURL(hedef as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else { throw Hata.yazilamadi }
        var ozellik = (CGImageSourceCopyPropertiesAtIndex(src, i, nil) as? [CFString: Any]) ?? [:]
        let saydam = (ozellik[kCGImagePropertyHasAlpha] as? Bool) ?? false
        ozellik[kCGImagePropertyPNGDictionary] = nil
        ozellik[kCGImageDestinationLossyCompressionQuality] = kalite
        if saydam {
            // JPG saydamlık desteklemez: beyaz zemine yerleştir
            guard let resim = CGImageSourceCreateImageAtIndex(src, i, nil), let zemin = beyazZemin(resim) else { throw Hata.acilamadi }
            CGImageDestinationAddImage(dst, zemin, ozellik as CFDictionary)
        } else {
            CGImageDestinationAddImageFromSource(dst, src, i, ozellik as CFDictionary)
        }
        guard CGImageDestinationFinalize(dst) else {
            try? FileManager.default.removeItem(at: hedef)
            throw Hata.yazilamadi
        }
    }

    static func beyazZemin(_ resim: CGImage) -> CGImage? {
        var uzay = resim.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)!
        if uzay.model != .rgb { uzay = CGColorSpace(name: CGColorSpace.sRGB)! }
        guard let ctx = CGContext(data: nil, width: resim.width, height: resim.height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: uzay, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        let r = CGRect(x: 0, y: 0, width: resim.width, height: resim.height)
        ctx.fill(r)
        ctx.draw(resim, in: r)
        return ctx.makeImage()
    }

    /// Aynı adda dosya varsa "ad 2.uz", "ad 3.uz" ...
    static func benzersiz(_ url: URL) -> URL {
        let fm = FileManager.default
        if !fm.fileExists(atPath: url.path) { return url }
        let kok = url.deletingPathExtension().lastPathComponent, uz = url.pathExtension
        let k = url.deletingLastPathComponent()
        var n = 2
        while true {
            let aday = k.appendingPathComponent(uz.isEmpty ? "\(kok) \(n)" : "\(kok) \(n).\(uz)")
            if !fm.fileExists(atPath: aday.path) { return aday }
            n += 1
        }
    }
}
