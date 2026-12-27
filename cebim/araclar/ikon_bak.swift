// Derlenen app'in ikonunu Finder'ın gördüğü gibi çizer: açık ve koyu zeminde, 512/128/32 px.
// swift ikon_bak.swift Cebim.app cikti.png  -> ayrıca köşe şeffaf mı diye "kose-seffaf=evet/hayir" yazar
import AppKit
let a = CommandLine.arguments
let ikon = NSWorkspace.shared.icon(forFile: a[1])
let W = 1400, H = 560
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: W, pixelsHigh: H, bitsPerSample: 8, samplesPerPixel: 4,
                           hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
for (i, zemin) in [NSColor(white: 0.93, alpha: 1), NSColor(white: 0.12, alpha: 1)].enumerated() {
    let x = CGFloat(i * 700)
    zemin.setFill(); NSRect(x: x, y: 0, width: 700, height: CGFloat(H)).fill()
    ikon.draw(in: NSRect(x: x + 20, y: 24, width: 512, height: 512))
    ikon.draw(in: NSRect(x: x + 550, y: 300, width: 128, height: 128))
    ikon.draw(in: NSRect(x: x + 598, y: 200, width: 32, height: 32))
}
NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: a[2]))
// Köşe şeffaflığı: .icns içindeki en büyük görselin köşe ve orta pikseli (CoreGraphics ile, bilinen bayt düzeni)
let icns = URL(fileURLWithPath: a[1] + "/Contents/Resources/AppIcon.icns")
let kaynak = CGImageSourceCreateWithURL(icns as CFURL, nil)!
var enIyi: CGImage? = nil
for i in 0..<CGImageSourceGetCount(kaynak) {
    if let g = CGImageSourceCreateImageAtIndex(kaynak, i, nil), g.width > (enIyi?.width ?? 0) { enIyi = g }
}
let g = enIyi!, N = g.width
var bayt = [UInt8](repeating: 0, count: N * N * 4)
let ctx = CGContext(data: &bayt, width: N, height: N, bitsPerComponent: 8, bytesPerRow: N * 4,
                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
ctx.draw(g, in: CGRect(x: 0, y: 0, width: N, height: N))
let alfa = { (x: Int, y: Int) in bayt[(y * N + x) * 4 + 3] }
let k = alfa(N / 85, N / 85), o = alfa(N / 2, N / 2)
print("kose-seffaf=\(k < 13 && o > 242 ? "evet" : "hayir") boy=\(N) kose=\(k) orta=\(o)")
