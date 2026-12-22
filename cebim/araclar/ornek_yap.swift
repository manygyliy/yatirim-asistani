// Test için sahte "telefon" klasörü üretir: fotoğraflar (HEIC/JPG, EXIF'li), ekran fotoğrafları, kaydedilmiş görsel, video.
// Kullanım: swift ornek_yap.swift <klasor>
import Cocoa
import ImageIO
import AVFoundation
import UniformTypeIdentifiers
import CoreImage

let klasor = URL(fileURLWithPath: CommandLine.arguments[1])
try? FileManager.default.createDirectory(at: klasor, withIntermediateDirectories: true)
let srgb = CGColorSpace(name: CGColorSpace.sRGB)!

func renk(_ h: Double, _ s: Double, _ b: Double) -> CGColor {
    let c = NSColor(calibratedHue: CGFloat(h), saturation: CGFloat(s), brightness: CGFloat(b), alpha: 1).usingColorSpace(.sRGB)!
    return c.cgColor
}

/// Manzara: gökyüzü gradyanı, güneş, tepeler
func manzara(_ w: Int, _ h: Int, ton: Double, saydam: Bool = false) -> CGImage {
    let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: srgb,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    if !saydam {
        let g = CGGradient(colorsSpace: srgb, colors: [renk(ton, 0.55, 0.95), renk(fmod(ton + 0.08, 1), 0.35, 1.0)] as CFArray, locations: [0, 1])!
        ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: h), end: CGPoint(x: 0, y: 0), options: [])
    }
    ctx.setFillColor(renk(0.13, 0.6, 1)); let r = Double(min(w, h)) * 0.09
    ctx.fillEllipse(in: CGRect(x: Double(w) * 0.72, y: Double(h) * 0.66, width: r * 2, height: r * 2))
    for (i, k) in [(0.55, 0.45), (0.38, 0.6), (0.2, 0.75)].enumerated() {
        ctx.setFillColor(renk(fmod(ton + 0.3 + Double(i) * 0.04, 1), 0.5, k.1))
        let p = CGMutablePath(); p.move(to: CGPoint(x: 0, y: 0))
        let n = 6
        for j in 0...n {
            let x = Double(w) * Double(j) / Double(n)
            let y = Double(h) * (k.0 + 0.08 * sin(Double(j) * 1.7 + Double(i) * 2 + ton * 10))
            p.addLine(to: CGPoint(x: x, y: y))
        }
        p.addLine(to: CGPoint(x: w, y: 0)); p.closeSubpath()
        ctx.addPath(p); ctx.fillPath()
    }
    return ctx.makeImage()!
}

/// Sahte telefon ekranı (ekran fotoğrafı görünümü)
func ekran(_ w: Int, _ h: Int, ton: Double) -> CGImage {
    let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: srgb,
                        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    ctx.setFillColor(CGColor(gray: 0.97, alpha: 1)); ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
    let s = Double(w) / 1179
    ctx.setFillColor(renk(ton, 0.7, 0.9)); ctx.fill(CGRect(x: 0, y: Double(h) - 330 * s, width: Double(w), height: 330 * s))
    for i in 0..<9 {
        let y = Double(h) - 450 * s - Double(i) * 210 * s
        ctx.setFillColor(CGColor(gray: 1, alpha: 1))
        ctx.addPath(CGPath(roundedRect: CGRect(x: 50 * s, y: y - 170 * s, width: Double(w) - 100 * s, height: 170 * s), cornerWidth: 30 * s, cornerHeight: 30 * s, transform: nil)); ctx.fillPath()
        ctx.setFillColor(renk(fmod(ton + Double(i) * 0.1, 1), 0.5, 0.95))
        ctx.fillEllipse(in: CGRect(x: 90 * s, y: y - 140 * s, width: 110 * s, height: 110 * s))
        ctx.setFillColor(CGColor(gray: 0.8, alpha: 1))
        ctx.fill(CGRect(x: 240 * s, y: y - 70 * s, width: 600 * s, height: 30 * s))
        ctx.fill(CGRect(x: 240 * s, y: y - 120 * s, width: 400 * s, height: 26 * s))
    }
    return ctx.makeImage()!
}

func yaz(_ ad: String, _ img: CGImage, tip: UTType, ozellik: [CFString: Any], tarih: String) {
    let u = klasor.appendingPathComponent(ad)
    let d = CGImageDestinationCreateWithURL(u as CFURL, tip.identifier as CFString, 1, nil)!
    var o = ozellik
    o[kCGImageDestinationLossyCompressionQuality] = 0.9
    CGImageDestinationAddImage(d, img, o as CFDictionary)
    if !CGImageDestinationFinalize(d) { print("YAZILAMADI \(ad)") }
    let f = DateFormatter(); f.dateFormat = "yyyy:MM:dd HH:mm:ss"
    try? FileManager.default.setAttributes([.creationDate: f.date(from: tarih)!, .modificationDate: f.date(from: tarih)!], ofItemAtPath: u.path)
}

func kamera(_ tarih: String, yon: Int = 1, gps: Bool = true) -> [CFString: Any] {
    var o: [CFString: Any] = [
        kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFMake: "Apple", kCGImagePropertyTIFFModel: "iPhone 15 Pro"],
        kCGImagePropertyExifDictionary: [kCGImagePropertyExifDateTimeOriginal: tarih, kCGImagePropertyExifLensModel: "iPhone 15 Pro back camera",
                                         kCGImagePropertyExifFNumber: 1.78, kCGImagePropertyExifExposureTime: 0.008],
        kCGImagePropertyOrientation: yon,
    ]
    if gps { o[kCGImagePropertyGPSDictionary] = [kCGImagePropertyGPSLatitude: 40.9903, kCGImagePropertyGPSLatitudeRef: "N",
                                                 kCGImagePropertyGPSLongitude: 29.0291, kCGImagePropertyGPSLongitudeRef: "E"] }
    return o
}

// Fotoğraflar
let tonlar = [0.58, 0.02, 0.33, 0.75, 0.10, 0.48, 0.90, 0.20]
for (i, t) in tonlar.enumerated() {
    let tarih = String(format: "2026:12:%02d 1%d:2%d:00", 10 + i, i % 10, i % 10)
    let yon = i == 2 ? 6 : 1   // biri yan çekilmiş (EXIF döndürme)
    yaz(String(format: "IMG_%04d.HEIC", 1001 + i), manzara(1200, 900, ton: t), tip: .heic, ozellik: kamera(tarih, yon: yon), tarih: tarih)
}
yaz("IMG_1009.JPG", manzara(1200, 900, ton: 0.64), tip: .jpeg, ozellik: kamera("2026:12:18 09:00:00"), tarih: "2026:12:18 09:00:00")
// Ekran boyutunda ama kamerayla çekilmiş fotoğraf (ekran fotoğrafı sayılmamalı)
yaz("IMG_1010.HEIC", manzara(1179, 2556, ton: 0.40), tip: .heic, ozellik: kamera("2026:12:19 08:00:00"), tarih: "2026:12:19 08:00:00")
// Ekran fotoğrafları
let ssExif: [CFString: Any] = [kCGImagePropertyExifDictionary: [kCGImagePropertyExifUserComment: "Screenshot", kCGImagePropertyExifDateTimeOriginal: "2026:12:20 10:00:00"]]
yaz("IMG_1011.PNG", ekran(1179, 2556, ton: 0.6), tip: .png, ozellik: ssExif, tarih: "2026:12:20 10:00:00")
yaz("IMG_1012.PNG", ekran(1290, 2796, ton: 0.0), tip: .png, ozellik: [:], tarih: "2026:12:20 11:00:00")            // yorum yok, boyut tutuyor
yaz("IMG_1013.HEIC", ekran(1206, 2622, ton: 0.3), tip: .heic, ozellik: ssExif, tarih: "2026:12:20 12:00:00")       // HDR ekran fotoğrafı (HEIC)
yaz("IMG_1014.PNG", ekran(2556, 1179, ton: 0.8), tip: .png, ozellik: ssExif, tarih: "2026:12:20 13:00:00")         // yatay
// Kaydedilmiş saydam görsel (ekran fotoğrafı değil)
yaz("IMG_1015.PNG", manzara(800, 600, ton: 0.5, saydam: true), tip: .png, ozellik: [:], tarih: "2026:12:21 09:00:00")

// Yer açma denemesi için (eski tarihli, listenin sonunda kalır):
// IMG_1020 = IMG_1001'in JPG kopyası, IMG_1021/1022 = 2 saniye arayla çok benzer kareler, IMG_1023 = bulanık, IMG_1024 = net, ayrıntılı
struct Rastgele { var t: UInt64; mutating func s() -> Double { t = t &* 6364136223846793005 &+ 1442695040888963407; return Double(t >> 11) / Double(1 << 53) } }
func doku(_ w: Int, _ h: Int, tohum: UInt64, kayma: Double = 0, isik: Double = 0) -> CGImage {
    let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: srgb, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    var r = Rastgele(t: tohum)
    ctx.setFillColor(renk(r.s(), 0.3, 0.55 + isik)); ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
    for _ in 0..<260 {
        let x = r.s() * Double(w) + kayma, y = r.s() * Double(h), b = 8 + r.s() * Double(w) / 7
        ctx.setFillColor(renk(r.s(), 0.35 + r.s() * 0.5, min(1, 0.25 + r.s() * 0.75 + isik)))
        if r.s() > 0.5 { ctx.fillEllipse(in: CGRect(x: x, y: y, width: b, height: b * (0.4 + r.s()))) }
        else { ctx.fill(CGRect(x: x, y: y, width: b * (0.3 + r.s()), height: b * 0.5)) }
    }
    // ince ayrıntı (kum/yaprak dokusu)
    for _ in 0..<5000 {
        ctx.setFillColor(CGColor(gray: r.s(), alpha: 0.5))
        ctx.fill(CGRect(x: r.s() * Double(w) + kayma, y: r.s() * Double(h), width: 2, height: 2))
    }
    return ctx.makeImage()!
}
func bulaniklastir(_ img: CGImage, _ yaricap: Double) -> CGImage {
    let ci = CIImage(cgImage: img).clampedToExtent().applyingGaussianBlur(sigma: yaricap).cropped(to: CGRect(x: 0, y: 0, width: img.width, height: img.height))
    return CIContext().createCGImage(ci, from: ci.extent)!
}
let ilkTarih = "2026:12:10 10:20:00"
yaz("IMG_1020.JPG", manzara(1200, 900, ton: 0.58), tip: .jpeg, ozellik: kamera("2026:12:10 10:20:00"), tarih: "2026:12:02 09:00:00")   // aynı çekim anı (kopya)
yaz("IMG_1021.HEIC", doku(1200, 900, tohum: 77), tip: .heic, ozellik: kamera("2026:12:03 12:00:00"), tarih: "2026:12:03 12:00:00")
yaz("IMG_1022.HEIC", bulaniklastir(doku(1200, 900, tohum: 77, kayma: 10, isik: 0.03), 1.6), tip: .heic, ozellik: kamera("2026:12:03 12:00:02"), tarih: "2026:12:03 12:00:02")
yaz("IMG_1023.JPG", bulaniklastir(doku(1200, 900, tohum: 501), 9), tip: .jpeg, ozellik: kamera("2026:12:04 15:00:00"), tarih: "2026:12:04 15:00:00")
yaz("IMG_1024.JPG", doku(1200, 900, tohum: 902), tip: .jpeg, ozellik: kamera("2026:12:05 15:00:00"), tarih: "2026:12:05 15:00:00")
_ = ilkTarih

// Video (2 saniye)
let videoURL = klasor.appendingPathComponent("IMG_1016.MOV")
try? FileManager.default.removeItem(at: videoURL)
let yazici = try! AVAssetWriter(outputURL: videoURL, fileType: .mov)
let giris = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 640, AVVideoHeightKey: 360])
let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: giris, sourcePixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: 640, kCVPixelBufferHeightKey as String: 360])
yazici.add(giris)
yazici.startWriting(); yazici.startSession(atSourceTime: .zero)
for k in 0..<60 {
    while !giris.isReadyForMoreMediaData { Thread.sleep(forTimeInterval: 0.01) }
    var pb: CVPixelBuffer?
    CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &pb)
    CVPixelBufferLockBaseAddress(pb!, [])
    let ctx = CGContext(data: CVPixelBufferGetBaseAddress(pb!), width: 640, height: 360, bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(pb!), space: srgb, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
    ctx.draw(manzara(640, 360, ton: 0.55 + Double(k) / 300), in: CGRect(x: 0, y: 0, width: 640, height: 360))
    CVPixelBufferUnlockBaseAddress(pb!, [])
    adaptor.append(pb!, withPresentationTime: CMTime(value: CMTimeValue(k), timescale: 30))
}
giris.markAsFinished()
let sem = DispatchSemaphore(value: 0)
yazici.finishWriting { sem.signal() }
sem.wait()
let vf = DateFormatter(); vf.dateFormat = "yyyy:MM:dd HH:mm:ss"
try? FileManager.default.setAttributes([.creationDate: vf.date(from: "2026:12:21 18:30:00")!, .modificationDate: vf.date(from: "2026:12:21 18:30:00")!], ofItemAtPath: videoURL.path)
// İkinci, daha büyük video (6 saniye, 1280x720)
func videoYaz(_ ad: String, _ w: Int, _ h: Int, kare: Int, tarih: String) {
    let u = klasor.appendingPathComponent(ad); try? FileManager.default.removeItem(at: u)
    let yz = try! AVAssetWriter(outputURL: u, fileType: .mov)
    let gr = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: w, AVVideoHeightKey: h,
        AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 8_000_000]])
    let ad2 = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: gr, sourcePixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: w, kCVPixelBufferHeightKey as String: h])
    yz.add(gr); yz.startWriting(); yz.startSession(atSourceTime: .zero)
    for k in 0..<kare {
        while !gr.isReadyForMoreMediaData { Thread.sleep(forTimeInterval: 0.01) }
        var pb: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, ad2.pixelBufferPool!, &pb)
        CVPixelBufferLockBaseAddress(pb!, [])
        let c = CGContext(data: CVPixelBufferGetBaseAddress(pb!), width: w, height: h, bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(pb!), space: srgb, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
        c.draw(doku(w, h, tohum: UInt64(1000 + k)), in: CGRect(x: 0, y: 0, width: w, height: h))
        CVPixelBufferUnlockBaseAddress(pb!, [])
        ad2.append(pb!, withPresentationTime: CMTime(value: CMTimeValue(k), timescale: 30))
    }
    gr.markAsFinished()
    let s2 = DispatchSemaphore(value: 0); yz.finishWriting { s2.signal() }; s2.wait()
    try? FileManager.default.setAttributes([.creationDate: vf.date(from: tarih)!, .modificationDate: vf.date(from: tarih)!], ofItemAtPath: u.path)
}
videoYaz("IMG_1025.MOV", 1280, 720, kare: 90, tarih: "2026:12:01 18:30:00")
print("Hazır: \(klasor.path)")
