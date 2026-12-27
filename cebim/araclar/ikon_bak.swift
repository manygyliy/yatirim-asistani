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
// Köşe şeffaflığı: 1024'lük ikon görüntüsünün köşe pikseli
let tek = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024, bitsPerSample: 8, samplesPerPixel: 4,
                           hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: tek)
ikon.draw(in: NSRect(x: 0, y: 0, width: 1024, height: 1024))
NSGraphicsContext.restoreGraphicsState()
let k = tek.colorAt(x: 12, y: 12)!.alphaComponent, o = tek.colorAt(x: 512, y: 512)!.alphaComponent
print("kose-seffaf=\(k < 0.05 && o > 0.95 ? "evet" : "hayir") kose=\(k) orta=\(o)")
