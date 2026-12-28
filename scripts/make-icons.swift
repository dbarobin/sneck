// Draws assets/logo/sneck.svg into every size of the app icon.
//   swift scripts/make-icons.swift
import AppKit

let root = URL(filePath: FileManager.default.currentDirectoryPath)
let source = root.appending(path: "assets/logo/sneck.svg")
let iconSet = root.appending(path: "App/Resources/Assets.xcassets/AppIcon.appiconset")
guard let image = NSImage(contentsOf: source) else { fatalError("Run this from the repository root.") }

func draw(_ pixels: Int, to url: URL) throws {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
                                  hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    NSGraphicsContext.current?.imageInterpolation = .high
    image.draw(in: NSRect(x: 0, y: 0, width: pixels, height: pixels))
    NSGraphicsContext.current?.flushGraphics()
    try bitmap.representation(using: .png, properties: [:])!.write(to: url)
}

try FileManager.default.createDirectory(at: iconSet, withIntermediateDirectories: true)
var images: [[String: String]] = []
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        try draw(points * scale, to: iconSet.appending(path: name))
        images.append(["idiom": "mac", "size": "\(points)x\(points)", "scale": "\(scale)x", "filename": name])
    }
}
let info: [String: Any] = ["author": "xcode", "version": 1]
func write(_ object: [String: Any], _ url: URL) throws {
    try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys]).write(to: url)
}
try write(["images": images, "info": info], iconSet.appending(path: "Contents.json"))
try write(["info": info], iconSet.deletingLastPathComponent().appending(path: "Contents.json"))
try draw(1024, to: root.appending(path: "assets/logo/sneck-1024.png"))
print("Drew \(images.count) icons")
