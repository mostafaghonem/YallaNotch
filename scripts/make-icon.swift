#!/usr/bin/env swift
// Draws the app icon and writes Support/AppIcon.icns: the notch hanging from the top edge,
// opened a little, with one apricot point of light.
// Usage: swift scripts/make-icon.swift [output.icns]
import AppKit

let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let output =
    CommandLine.arguments.count > 1
    ? URL(filePath: CommandLine.arguments[1]) : root.appending(path: "Support/AppIcon.icns")

let space = CGColorSpace(name: CGColorSpace.sRGB)!
func colour(_ hex: Int) -> CGColor {
    CGColor(
        colorSpace: space,
        components: [
            CGFloat((hex >> 16) & 0xFF) / 255, CGFloat((hex >> 8) & 0xFF) / 255, CGFloat(hex & 0xFF) / 255, 1,
        ])!
}

/// Solid slate: the black stands out on it, and it stands out on a light and on a dark desktop.
let plate = colour(0x5C6C84)
let hardware = colour(0x000000)
/// The app's accent.
let apricot = colour(0xFFB35C)

/// The drawing at one size, in units of a 1024 canvas with y pointing down.
struct Design {
    /// The width of the black shape and how far down the canvas it reaches.
    var width: CGFloat
    var bottom: CGFloat
    var corner: CGFloat
    /// The radius of the two inward curves where it leaves the top edge.
    var shoulder: CGFloat
    var light: CGFloat
    var lightCentre: CGFloat
}

/// Small sizes are drawn again, not scaled down: the shape is larger, the light much larger and
/// the edges of the black shape fall on whole pixels. At 32 pixels the shoulders are left out.
func design(pixels: Int) -> Design {
    let unit = 1024 / CGFloat(pixels)
    switch pixels {
    case 32:
        return Design(
            width: 18 * unit, bottom: 18 * unit, corner: 5 * unit, shoulder: 0, light: 6 * unit,
            lightCentre: 12 * unit)
    case 64:
        return Design(
            width: 34 * unit, bottom: 30 * unit, corner: 9 * unit, shoulder: 2 * unit, light: 9 * unit,
            lightCentre: 20 * unit)
    default:
        return Design(width: 440, bottom: 420, corner: 116, shoulder: 40, light: 120, lightCentre: 284)
    }
}

/// The plate, on the system's icon grid: 824 of 1024, with a margin of 100. The system gives an
/// icon of another shape a grey plate of its own behind it.
let plateRect = CGRect(x: 100, y: 100, width: 824, height: 824)
let plateCorner: CGFloat = 186

func blackShape(_ d: Design) -> CGPath {
    let left = 512 - d.width / 2
    let right = 512 + d.width / 2
    let top = plateRect.minY
    let path = CGMutablePath()
    path.move(to: CGPoint(x: left - d.shoulder, y: 0))
    path.addLine(to: CGPoint(x: left - d.shoulder, y: top))
    if d.shoulder > 0 {
        path.addArc(
            tangent1End: CGPoint(x: left, y: top), tangent2End: CGPoint(x: left, y: top + d.shoulder),
            radius: d.shoulder)
    }
    path.addArc(
        tangent1End: CGPoint(x: left, y: d.bottom), tangent2End: CGPoint(x: 512, y: d.bottom), radius: d.corner)
    path.addArc(
        tangent1End: CGPoint(x: right, y: d.bottom), tangent2End: CGPoint(x: right, y: top), radius: d.corner)
    if d.shoulder > 0 {
        path.addArc(
            tangent1End: CGPoint(x: right, y: top), tangent2End: CGPoint(x: right + d.shoulder, y: top),
            radius: d.shoulder)
    }
    path.addLine(to: CGPoint(x: right + d.shoulder, y: top))
    path.addLine(to: CGPoint(x: right + d.shoulder, y: 0))
    path.closeSubpath()
    return path
}

func draw(pixels: Int) -> Data {
    let context = CGContext(
        data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: space,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let scale = CGFloat(pixels) / 1024
    context.translateBy(x: 0, y: CGFloat(pixels))
    context.scaleBy(x: scale, y: -scale)

    context.addPath(
        CGPath(roundedRect: plateRect, cornerWidth: plateCorner, cornerHeight: plateCorner, transform: nil))
    context.clip()
    context.setFillColor(plate)
    context.fill(plateRect)

    let d = design(pixels: pixels)
    context.setFillColor(hardware)
    context.addPath(blackShape(d))
    context.fillPath()

    context.setFillColor(apricot)
    context.fillEllipse(
        in: CGRect(x: 512 - d.light / 2, y: d.lightCentre - d.light / 2, width: d.light, height: d.light))

    let image = NSBitmapImageRep(cgImage: context.makeImage()!)
    return image.representation(using: .png, properties: [:])!
}

let iconset = FileManager.default.temporaryDirectory.appending(path: "notch-\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: iconset) }

// No 1x image for 16 and 32 points. `iconutil` stores those two in an older form (`ic04`, `ic05`),
// and macOS 27 draws that form on a grey plate of its own. Without them it shrinks a larger image.
for points in [16, 32, 128, 256, 512] {
    if points > 32 {
        try draw(pixels: points).write(to: iconset.appending(path: "icon_\(points)x\(points).png"))
    }
    try draw(pixels: points * 2).write(to: iconset.appending(path: "icon_\(points)x\(points)@2x.png"))
}

let iconutil = Process()
iconutil.executableURL = URL(filePath: "/usr/bin/iconutil")
iconutil.arguments = [
    "-c", "icns", iconset.path(percentEncoded: false), "-o", output.path(percentEncoded: false),
]
try iconutil.run()
iconutil.waitUntilExit()
guard iconutil.terminationStatus == 0 else {
    try? FileManager.default.removeItem(at: iconset)
    exit(1)
}
print("wrote \(output.path(percentEncoded: false))")
