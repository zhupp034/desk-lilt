#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

guard CommandLine.arguments.count == 2 else {
    fputs("Usage: generate-icon.swift <output.iconset>\n", stderr)
    exit(1)
}

let iconsetURL = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: iconsetURL, withIntermediateDirectories: true)

func renderIcon(pixelSize: Int) -> Data {
    // Draw in a 1024-point artboard. CGContext shadow offsets are in device pixels.
    let scale = CGFloat(pixelSize) / 1024
    let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
    guard let ctx = CGContext(
        data: nil,
        width: pixelSize,
        height: pixelSize,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: bitmapInfo
    ) else {
        fatalError("Failed to create CGContext")
    }

    ctx.scaleBy(x: scale, y: scale)
    let compact = pixelSize <= 32

    func color(_ rgb: UInt32, _ alpha: CGFloat = 1) -> CGColor {
        CGColor(
            red: CGFloat((rgb >> 16) & 255) / 255,
            green: CGFloat((rgb >> 8) & 255) / 255,
            blue: CGFloat(rgb & 255) / 255,
            alpha: alpha
        )
    }

    func paint(_ path: CGPath, _ colors: [CGColor], from: CGPoint, to: CGPoint, shadow: CGFloat = 0) {
        ctx.saveGState()
        if shadow > 0 {
            ctx.setShadow(offset: CGSize(width: 0, height: -shadow * scale),
                          blur: 2 * shadow * scale, color: color(0x070D31, 0.38))
            ctx.setFillColor(colors.last!)
            ctx.addPath(path)
            ctx.fillPath()
            ctx.setShadow(offset: .zero, blur: 0, color: nil)
        }
        ctx.addPath(path)
        ctx.clip()
        let gradient = CGGradient(colorsSpace: colorSpace, colors: colors as CFArray, locations: nil)!
        ctx.drawLinearGradient(gradient, start: from, end: to,
                               options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        ctx.restoreGState()
    }

    let inset: CGFloat = compact ? 64 : 100
    let frame = CGRect(x: 0, y: 0, width: 1024, height: 1024).insetBy(dx: inset, dy: inset)
    let tile = CGPath(roundedRect: frame, cornerWidth: 190, cornerHeight: 190, transform: nil)
    paint(tile, [color(0x6761FF), color(0x3444CA), color(0x151554)],
          from: CGPoint(x: 320, y: 924), to: CGPoint(x: 730, y: 110), shadow: compact ? 0 : 16)

    if !compact {
        ctx.saveGState()
        ctx.addPath(tile)
        ctx.clip()
        let center = CGPoint(x: 125, y: 90)
        let glow = [color(0x008DFF, 0.93), color(0x008DFF, 0)]
        let gradient = CGGradient(colorsSpace: colorSpace, colors: glow as CFArray, locations: nil)!
        ctx.drawRadialGradient(gradient, startCenter: center, startRadius: 0,
                               endCenter: center, endRadius: 610, options: [])
        ctx.setStrokeColor(color(0xFFFFFF, 0.26))
        ctx.setLineWidth(8)
        ctx.addPath(tile)
        ctx.strokePath()
        ctx.restoreGState()
    }

    // The exposed edges of a second window echo the D without cluttering its counter.
    let back = CGMutablePath()
    back.move(to: CGPoint(x: 265, y: 393))
    back.addCurve(to: CGPoint(x: 207, y: 470), control1: CGPoint(x: 230, y: 405),
                  control2: CGPoint(x: 207, y: 430))
    back.addLine(to: CGPoint(x: 207, y: 696))
    back.addArc(tangent1End: CGPoint(x: 207, y: 793), tangent2End: CGPoint(x: 304, y: 793), radius: 97)
    back.addLine(to: CGPoint(x: 531, y: 793))
    back.addCurve(to: CGPoint(x: 613, y: 739), control1: CGPoint(x: 571, y: 793),
                  control2: CGPoint(x: 598, y: 776))
    back.addLine(to: CGPoint(x: 365, y: 739))
    back.addArc(tangent1End: CGPoint(x: 265, y: 739), tangent2End: CGPoint(x: 265, y: 639), radius: 100)
    back.closeSubpath()
    paint(back, [color(0xADFFEA), color(0x44E3FD), color(0x4592FF)],
          from: CGPoint(x: 405, y: 793), to: CGPoint(x: 207, y: 390))

    // Round the stem into the upper arch and sweep the lower stroke out to the left.
    let d = CGMutablePath()
    d.move(to: CGPoint(x: 310, y: 386))
    d.addLine(to: CGPoint(x: 310, y: 615))
    d.addArc(tangent1End: CGPoint(x: 310, y: 698), tangent2End: CGPoint(x: 393, y: 698), radius: 83)
    d.addLine(to: CGPoint(x: 560, y: 698))
    d.addCurve(to: CGPoint(x: 811, y: 468), control1: CGPoint(x: 709, y: 698),
               control2: CGPoint(x: 811, y: 609))
    d.addCurve(to: CGPoint(x: 553, y: 234), control1: CGPoint(x: 811, y: 325),
               control2: CGPoint(x: 708, y: 234))
    d.addLine(to: CGPoint(x: 210, y: 234))
    d.addCurve(to: CGPoint(x: 375, y: 343), control1: CGPoint(x: 245, y: 311),
               control2: CGPoint(x: 303, y: 343))
    d.addLine(to: CGPoint(x: 553, y: 343))
    d.addCurve(to: CGPoint(x: 689, y: 468), control1: CGPoint(x: 638, y: 343),
               control2: CGPoint(x: 689, y: 392))
    d.addCurve(to: CGPoint(x: 553, y: 590), control1: CGPoint(x: 689, y: 545),
               control2: CGPoint(x: 637, y: 590))
    d.addLine(to: CGPoint(x: 426, y: 590))
    d.addLine(to: CGPoint(x: 426, y: 431))
    d.addCurve(to: CGPoint(x: 310, y: 386), control1: CGPoint(x: 399, y: 431),
               control2: CGPoint(x: 348, y: 425))
    d.closeSubpath()
    paint(d, [color(0xFFFFFF), color(0xF4FBFF), color(0x79FCF4)],
          from: CGPoint(x: 607, y: 620), to: CGPoint(x: 451, y: 234), shadow: compact ? 0 : 15)

    guard let image = ctx.makeImage() else {
        fatalError("Failed to make CGImage")
    }
    let rep = NSBitmapImageRep(cgImage: image)
    guard let png = rep.representation(using: .png, properties: [:]) else {
        fatalError("Failed to encode PNG")
    }
    return png
}

let specs: [(name: String, px: Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024),
]

for spec in specs {
    let data = renderIcon(pixelSize: spec.px)
    try data.write(to: iconsetURL.appendingPathComponent(spec.name))
}
