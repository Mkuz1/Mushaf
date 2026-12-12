// make-assets.swift <icon.png> <Assets.xcassets>: the visionOS layered app icon (AppIcon.solidimagestack) from
// Mushaf's square icon. Back: Mushaf's emerald. Front: the icon, inset on a transparent layer, so it lifts off
// the green with visionOS's depth effect. Both 1024 x 1024 (visionOS masks them to a circle).
import AppKit

let args = CommandLine.arguments
guard args.count == 3, let icon = NSImage(contentsOfFile: args[1]) else { fatalError("usage: make-assets <icon.png> <dir>") }
let root = URL(fileURLWithPath: args[2])
let fm = FileManager.default
try? fm.removeItem(at: root)
let info: [String: Any] = ["author": "xcode", "version": 1]

func write(_ json: [String: Any], _ dir: URL) {
    try! fm.createDirectory(at: dir, withIntermediateDirectories: true)
    let data = try! JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted, .sortedKeys])
    try! data.write(to: dir.appendingPathComponent("Contents.json"))
}

func png(_ url: URL, background: Bool, iconScale: CGFloat) {
    let n = 1024
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let N = CGFloat(n)
    if background {
        NSGradient(starting: NSColor(red: 0.03, green: 0.20, blue: 0.15, alpha: 1),
                   ending: NSColor(red: 0.01, green: 0.11, blue: 0.08, alpha: 1))!
            .draw(in: NSRect(x: 0, y: 0, width: N, height: N), angle: -90)
    }
    if iconScale > 0 {
        let s = N * iconScale
        icon.draw(in: NSRect(x: (N - s) / 2, y: (N - s) / 2, width: s, height: s))
    }
    NSGraphicsContext.restoreGraphicsState()
    try! rep.representation(using: .png, properties: [:])!.write(to: url)
}

write(["info": info], root)
let stack = root.appendingPathComponent("AppIcon.solidimagestack")
write(["info": info, "layers": [["filename": "Front.solidimagestacklayer"], ["filename": "Back.solidimagestacklayer"]]], stack)
for (name, background, scale) in [("Front", false, CGFloat(0.86)), ("Back", true, CGFloat(0))] {
    let layer = stack.appendingPathComponent("\(name).solidimagestacklayer")
    write(["info": info], layer)
    let set = layer.appendingPathComponent("Content.imageset")
    write(["info": info, "images": [["filename": "\(name).png", "idiom": "vision", "scale": "2x"]]], set)
    png(set.appendingPathComponent("\(name).png"), background: background, iconScale: scale)
}
