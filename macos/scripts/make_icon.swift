#!/usr/bin/env swift
// Renders Nikon Pill's vector capsule icon directly into a macOS .icns file (CoreGraphics + ImageIO, zero iconutil/Python).
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let outPath = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "build/AppIcon.icns"

func renderIcon(px: Int) -> CGImage {
    let size = CGFloat(px)
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(
        data: nil,
        width: px,
        height: px,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: cs,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!

    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    let pad = size * 0.08
    let tileRect = CGRect(x: pad, y: pad, width: size - pad * 2, height: size - pad * 2)
    let tilePath = CGPath(roundedRect: tileRect, cornerWidth: size * 0.20, cornerHeight: size * 0.20, transform: nil)

    ctx.saveGState()
    ctx.addPath(tilePath)
    ctx.clip()
    let bgColors = [
        CGColor(colorSpace: cs, components: [0.14, 0.15, 0.17, 1.0])!,
        CGColor(colorSpace: cs, components: [0.08, 0.09, 0.10, 1.0])!
    ] as CFArray
    let bgGrad = CGGradient(colorsSpace: cs, colors: bgColors, locations: [0.0, 1.0])!
    ctx.drawLinearGradient(bgGrad, start: CGPoint(x: 0, y: size), end: CGPoint(x: 0, y: 0), options: [])
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(tilePath)
    ctx.setStrokeColor(CGColor(colorSpace: cs, components: [1, 1, 1, 0.10])!)
    ctx.setLineWidth(max(1.0, size * 0.01))
    ctx.strokePath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.translateBy(x: size / 2, y: size / 2)
    ctx.rotate(by: .pi / 4)

    let pillW = size * 0.62
    let pillH = size * 0.31
    let pillRect = CGRect(x: -pillW / 2, y: -pillH / 2, width: pillW, height: pillH)
    let pillPath = CGPath(roundedRect: pillRect, cornerWidth: pillH / 2, cornerHeight: pillH / 2, transform: nil)

    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -size * 0.02),
        blur: size * 0.05,
        color: CGColor(colorSpace: cs, components: [0, 0, 0, 0.45])!
    )
    ctx.addPath(pillPath)
    ctx.setFillColor(CGColor(colorSpace: cs, components: [0, 0, 0, 1])!)
    ctx.fillPath()
    ctx.restoreGState()

    ctx.addPath(pillPath)
    ctx.clip()

    let leftRect = CGRect(x: -pillW / 2, y: -pillH / 2, width: pillW / 2, height: pillH)
    ctx.saveGState()
    ctx.clip(to: leftRect)
    let redColors = [
        CGColor(colorSpace: cs, components: [0.96, 0.26, 0.22, 1])!,
        CGColor(colorSpace: cs, components: [0.76, 0.10, 0.14, 1])!
    ] as CFArray
    let redGrad = CGGradient(colorsSpace: cs, colors: redColors, locations: [0.0, 1.0])!
    ctx.drawLinearGradient(redGrad, start: CGPoint(x: 0, y: pillH / 2), end: CGPoint(x: 0, y: -pillH / 2), options: [])
    ctx.restoreGState()

    let rightRect = CGRect(x: 0, y: -pillH / 2, width: pillW / 2, height: pillH)
    ctx.saveGState()
    ctx.clip(to: rightRect)
    let goldColors = [
        CGColor(colorSpace: cs, components: [1.0, 0.86, 0.20, 1])!,
        CGColor(colorSpace: cs, components: [0.92, 0.65, 0.04, 1])!
    ] as CFArray
    let goldGrad = CGGradient(colorsSpace: cs, colors: goldColors, locations: [0.0, 1.0])!
    ctx.drawLinearGradient(goldGrad, start: CGPoint(x: 0, y: pillH / 2), end: CGPoint(x: 0, y: -pillH / 2), options: [])
    ctx.restoreGState()

    let glossRect = CGRect(x: -pillW * 0.36, y: pillH * 0.12, width: pillW * 0.72, height: pillH * 0.20)
    let glossPath = CGPath(roundedRect: glossRect, cornerWidth: glossRect.height / 2, cornerHeight: glossRect.height / 2, transform: nil)
    ctx.addPath(glossPath)
    ctx.setFillColor(CGColor(colorSpace: cs, components: [1, 1, 1, 0.42])!)
    ctx.fillPath()

    ctx.restoreGState()
    return ctx.makeImage()!
}

func pngBytes(for image: CGImage) -> Data {
    let data = NSMutableData()
    let dest = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, image, nil)
    CGImageDestinationFinalize(dest)
    return data as Data
}

// Standard modern macOS .icns PNG chunks
let entries: [(String, Int)] = [
    ("icp4", 16),
    ("icp5", 32),
    ("icp6", 64),
    ("ic07", 128),
    ("ic08", 256),
    ("ic09", 512),
    ("ic10", 1024),
    ("ic11", 32),
    ("ic12", 64),
    ("ic13", 256),
    ("ic14", 512)
]

var body = Data()
for (fourCC, px) in entries {
    let png = pngBytes(for: renderIcon(px: px))
    body.append(fourCC.data(using: .ascii)!)
    var len = UInt32(8 + png.count).bigEndian
    body.append(Data(bytes: &len, count: 4))
    body.append(png)
}

var icns = Data("icns".utf8)
var totalLen = UInt32(8 + body.count).bigEndian
icns.append(Data(bytes: &totalLen, count: 4))
icns.append(body)

let outURL = URL(fileURLWithPath: outPath)
try FileManager.default.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true)
try icns.write(to: outURL)
print("Generated \(outPath) (\(icns.count) bytes)")
