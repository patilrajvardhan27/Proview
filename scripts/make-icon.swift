// Builds ProView's app icon from Resources/AppIcon-source.png and writes Resources/AppIcon.icns
// (plus Resources/AppIcon.png, a 1024-pixel preview).
// Run with: swift scripts/make-icon.swift   (Command Line Tools are enough)
//
// The source artwork is a rounded square on a plain white background. The script removes the
// white around the square (keeping the soft drop shadow as real transparency), then scales and centres the square
// so it fills Apple's icon grid: an 824-pixel body in a 1024-pixel canvas.
import AppKit

let root = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent().deletingLastPathComponent()
let sourceURL = root.appendingPathComponent("Resources/AppIcon-source.png")
let iconset = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon.iconset", isDirectory: true)
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

guard let sourceImage = NSImage(contentsOf: sourceURL),
      let cg = sourceImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
    fatalError("Cannot read \(sourceURL.path)")
}

// Copy the source into an RGBA buffer we can edit.
let w = cg.width, h = cg.height
var px = [UInt8](repeating: 0, count: w * h * 4)
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let info = CGImageAlphaInfo.premultipliedLast.rawValue
px.withUnsafeMutableBytes { buffer in
    let ctx = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                        space: space, bitmapInfo: info)!
    ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
}

// The icon body: the rounded square in the source, in source pixels (top-left origin).
// Measured from Resources/AppIcon-source.png; update these if the artwork changes.
let body = CGRect(x: 148, y: 138, width: 955, height: 953)
let cornerRadius: CGFloat = 190

// An anti-aliased coverage mask of the body (1 inside, 0 outside). A geometric mask is used
// rather than a flood fill because the white string meets the background at the top edge.
var mask = [UInt8](repeating: 0, count: w * h)
mask.withUnsafeMutableBytes { buffer in
    let ctx = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                        space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
    ctx.setFillColor(gray: 1, alpha: 1)
    // Buffer row 0 is the top of the image; CGContext's origin is bottom-left, so flip y.
    let flipped = CGRect(x: body.minX, y: CGFloat(h) - body.maxY, width: body.width, height: body.height)
    ctx.addPath(CGPath(roundedRect: flipped.insetBy(dx: 1, dy: 1), cornerWidth: cornerRadius,
                       cornerHeight: cornerRadius, transform: nil))
    ctx.fillPath()
}

// Outside the body, remove the white matte: a pixel c over white becomes colour c' with alpha a,
// where c = a*c' + (1-a). White turns transparent and the grey-blue shadow turns translucent.
// Along the body's edge, blend the opaque body with that by the mask's coverage.
for i in 0..<(w * h) {
    let m = Double(mask[i]) / 255
    if m >= 1 { continue }
    let r = Double(px[i * 4]) / 255, g = Double(px[i * 4 + 1]) / 255, b = Double(px[i * 4 + 2]) / 255
    var a = max(1 - r, 1 - g, 1 - b)
    if a < 0.02 { a = 0 }  // faint off-white noise
    // Premultiplied outside value: c - (1 - a). Inside value: c with alpha 1.
    let outside = [r - (1 - a), g - (1 - a), b - (1 - a)].map { max(0, $0) }
    let channels = [r, g, b]
    for k in 0..<3 {
        let v = m * channels[k] + (1 - m) * outside[k]
        px[i * 4 + k] = UInt8(max(0, min(255, v * 255)).rounded())
    }
    px[i * 4 + 3] = UInt8(max(0, min(255, (m + (1 - m) * a) * 255)).rounded())
}

let cleaned: CGImage = px.withUnsafeMutableBytes { buffer in
    CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
              space: space, bitmapInfo: info)!.makeImage()!
}

let bodyWidth = Double(body.width)
let bodyCentre = CGPoint(x: body.midX, y: body.midY)

/// Renders the icon at `pixels` square, with the body filling 824/1024 of the canvas.
func render(pixels: Int) -> Data {
    let scale = Double(pixels) * 824 / 1024 / bodyWidth
    let ctx = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                        space: space, bitmapInfo: info)!
    ctx.interpolationQuality = .high
    // Buffer rows run top-down; CGContext's origin is bottom-left, so flip y.
    let originX = Double(pixels) / 2 - bodyCentre.x * scale
    let originY = Double(pixels) / 2 - (Double(h) - bodyCentre.y) * scale
    ctx.draw(cleaned, in: CGRect(x: originX, y: originY, width: Double(w) * scale, height: Double(h) * scale))
    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    return rep.representation(using: .png, properties: [:])!
}

for points in [16, 32, 128, 256, 512] {
    for factor in [1, 2] {
        let name = factor == 1 ? "icon_\(points)x\(points).png" : "icon_\(points)x\(points)@2x.png"
        try render(pixels: points * factor).write(to: iconset.appendingPathComponent(name))
    }
}
let preview = root.appendingPathComponent("Resources/AppIcon.png")
try render(pixels: 1024).write(to: preview)

let output = root.appendingPathComponent("Resources/AppIcon.icns")
let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", output.path]
try iconutil.run()
iconutil.waitUntilExit()
guard iconutil.terminationStatus == 0 else { fatalError("iconutil failed") }
print("Wrote \(output.path) and \(preview.path)")
