#!/usr/bin/env swift
import AppKit
import Foundation

guard CommandLine.arguments.count >= 3 else {
    fputs("Usage: generate-icon.swift <artwork-out.png> <output.iconset> [preview.png]\n", stderr)
    exit(1)
}

let artworkOutURL = URL(fileURLWithPath: CommandLine.arguments[1])
let iconsetURL = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
try FileManager.default.createDirectory(at: iconsetURL, withIntermediateDirectories: true)

/// Harmonious low-saturation 4-panel Apple/Nordic matte palette (balanced perceptual brightness & ~48% saturation).
/// Divided into the 4 natural envelope panels (Top, Right, Bottom, Left) with mathematically equal 25% area each.
let panelTop    = NSColor(srgbRed: 0.902, green: 0.773, blue: 0.435, alpha: 1.0) // Muted Honey       #E6C56F
let panelLeft   = NSColor(srgbRed: 0.875, green: 0.494, blue: 0.494, alpha: 1.0) // Soft Coral Rose   #DF7E7E
let panelRight  = NSColor(srgbRed: 0.451, green: 0.620, blue: 0.878, alpha: 1.0) // Calm Slate Blue   #739EE0
let panelBottom = NSColor(srgbRed: 0.494, green: 0.757, blue: 0.608, alpha: 1.0) // Nordic Sage Mint  #7EC19B

/// Draws the flat 4-panel equal-area envelope artwork inside `rect`.
func drawFourPanelEnvelopeArtwork(in cg: CGContext, rect: CGRect) {
    // 1. Soft ceramic-white background with whisper-subtle vertical luminosity
    cg.saveGState()
    let bgColors = [
        NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 1.0).cgColor,
        NSColor(srgbRed: 0.968, green: 0.972, blue: 0.984, alpha: 1.0).cgColor
    ] as CFArray
    if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: bgColors, locations: [0.0, 1.0]) {
        cg.drawLinearGradient(
            grad,
            start: CGPoint(x: rect.midX, y: rect.maxY),
            end: CGPoint(x: rect.midX, y: rect.minY),
            options: []
        )
    }
    cg.restoreGState()

    // 2. Centered envelope rounded rectangle geometry
    let envW = rect.width * 0.73
    let envH = rect.height * 0.515
    let envRect = CGRect(
        x: rect.midX - envW / 2.0,
        y: rect.midY - envH / 2.0,
        width: envW,
        height: envH
    )
    let envRadius = envH * 0.145
    let envPath = CGPath(roundedRect: envRect, cornerWidth: envRadius, cornerHeight: envRadius, transform: nil)

    // 3. Four balanced envelope panels with the iconic V-flap notch dipping into the bottom panel
    //    Geometry chosen so Top == Bottom (~31% each) and Left == Right (~19% each), with a crisp V-notch.
    let tl = CGPoint(x: envRect.minX, y: envRect.maxY)
    let tr = CGPoint(x: envRect.maxX, y: envRect.maxY)
    let br = CGPoint(x: envRect.maxX, y: envRect.minY)
    let bl = CGPoint(x: envRect.minX, y: envRect.minY)

    let apex = CGPoint(x: envRect.midX, y: envRect.minY + envH * 0.37)
    let joinT: CGFloat = 0.74
    let leftJoin = CGPoint(
        x: tl.x + (apex.x - tl.x) * joinT,
        y: tl.y + (apex.y - tl.y) * joinT
    )
    let rightJoin = CGPoint(
        x: tr.x + (apex.x - tr.x) * joinT,
        y: tr.y + (apex.y - tr.y) * joinT
    )

    cg.saveGState()
    cg.addPath(envPath)
    cg.clip()

    func fillPolygon(_ pts: [CGPoint], color: NSColor) {
        guard let first = pts.first else { return }
        cg.beginPath()
        cg.move(to: first)
        for p in pts.dropFirst() { cg.addLine(to: p) }
        cg.closePath()
        cg.setFillColor(color.cgColor)
        cg.fillPath()
    }

    // Bottom panel (notched envelope base wrapping up around the top V-flap tip)
    fillPolygon([bl, leftJoin, apex, rightJoin, br], color: panelBottom)
    // Left panel
    fillPolygon([tl, bl, leftJoin], color: panelLeft)
    // Right panel
    fillPolygon([tr, br, rightJoin], color: panelRight)
    // Top V-flap panel
    fillPolygon([tl, tr, apex], color: panelTop)

    // 4. Crisp white geometric envelope fold strokes
    let grooveWidth = max(1.3, envW * 0.052)
    let foldColor = NSColor(srgbRed: 0.992, green: 0.994, blue: 0.998, alpha: 1.0).cgColor
    cg.setStrokeColor(foldColor)
    cg.setLineWidth(grooveWidth)
    cg.setLineCap(.butt)
    cg.setLineJoin(.round)

    // Extend endpoints slightly past corners so the rounded envelope clip produces clean miters
    let bleed = envRadius * 0.18
    let tlOut = CGPoint(x: envRect.minX - bleed, y: envRect.maxY + bleed)
    let trOut = CGPoint(x: envRect.maxX + bleed, y: envRect.maxY + bleed)
    let blOut = CGPoint(x: envRect.minX - bleed, y: envRect.minY - bleed)
    let brOut = CGPoint(x: envRect.maxX + bleed, y: envRect.minY - bleed)

    // Lower fold lines stopping cleanly at the V-flap sides (forming the iconic notched bottom silhouette!)
    cg.beginPath()
    cg.move(to: blOut)
    cg.addLine(to: leftJoin)
    cg.move(to: brOut)
    cg.addLine(to: rightJoin)
    cg.strokePath()

    // Rounded top V-flap fill & continuous white V-stroke carving the notch into the bottom green panel
    let apexRadius = envW * 0.052
    let vFlapFill = CGMutablePath()
    vFlapFill.move(to: tlOut)
    vFlapFill.addArc(tangent1End: apex, tangent2End: trOut, radius: apexRadius)
    vFlapFill.addLine(to: trOut)
    vFlapFill.closeSubpath()
    cg.setFillColor(panelTop.cgColor)
    cg.addPath(vFlapFill)
    cg.fillPath()

    let vFlapStroke = CGMutablePath()
    vFlapStroke.move(to: tlOut)
    vFlapStroke.addArc(tangent1End: apex, tangent2End: trOut, radius: apexRadius)
    vFlapStroke.addLine(to: trOut)
    cg.setStrokeColor(foldColor)
    cg.setLineWidth(grooveWidth)
    cg.addPath(vFlapStroke)
    cg.strokePath()

    cg.restoreGState()
}

/// Renders the square source artwork (1024x1024) for websites / docs / Assets.
func renderFlatSourceArtwork(pixelSize: Int) -> Data? {
    let s = CGFloat(pixelSize)
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixelSize,
        pixelsHigh: pixelSize,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else { return nil }

    NSGraphicsContext.saveGraphicsState()
    guard let nsCtx = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
    NSGraphicsContext.current = nsCtx
    nsCtx.imageInterpolation = .high
    drawFourPanelEnvelopeArtwork(in: nsCtx.cgContext, rect: CGRect(x: 0, y: 0, width: s, height: s))
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

/// Composites the vector artwork into Apple's exact macOS squircle safe frame
/// with ~9.5% Dock margin, soft drop shadow, and subtle crisp rim.
func renderMacOSIcon(pixelSize: Int) -> Data? {
    let s = CGFloat(pixelSize)
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixelSize,
        pixelsHigh: pixelSize,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else { return nil }

    NSGraphicsContext.saveGraphicsState()
    guard let nsCtx = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
    NSGraphicsContext.current = nsCtx
    nsCtx.imageInterpolation = .high
    let cg = nsCtx.cgContext

    cg.clear(CGRect(x: 0, y: 0, width: s, height: s))

    let inset = s * 0.095
    let cardRect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let cornerRadius = cardRect.width * 0.228
    let cardPath = NSBezierPath(roundedRect: cardRect, xRadius: cornerRadius, yRadius: cornerRadius)

    // Soft Apple-standard Dock drop shadow
    cg.saveGState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor(calibratedWhite: 0.0, alpha: 0.24)
    shadow.shadowOffset = NSSize(width: 0, height: -s * 0.018)
    shadow.shadowBlurRadius = s * 0.040
    shadow.set()
    NSColor.white.setFill()
    cardPath.fill()
    cg.restoreGState()

    // Draw razor-sharp 4-panel vector envelope clipped inside squircle
    cg.saveGState()
    cardPath.addClip()
    drawFourPanelEnvelopeArtwork(in: cg, rect: cardRect)
    cg.restoreGState()

    // Subtle precision border so light-ceramic icons stay crisp on light desktops too
    cardPath.lineWidth = max(1.0, s * 0.0055)
    NSColor(calibratedWhite: 0.0, alpha: 0.085).setStroke()
    cardPath.stroke()

    let innerRect = cardRect.insetBy(dx: max(0.5, s * 0.005), dy: max(0.5, s * 0.005))
    let innerPath = NSBezierPath(
        roundedRect: innerRect,
        xRadius: max(1, cornerRadius - s * 0.005),
        yRadius: max(1, cornerRadius - s * 0.005)
    )
    innerPath.lineWidth = max(0.75, s * 0.0045)
    NSColor.white.withAlphaComponent(0.70).setStroke()
    innerPath.stroke()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

let specs: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

for (filename, px) in specs {
    if let png = renderMacOSIcon(pixelSize: px) {
        try png.write(to: iconsetURL.appendingPathComponent(filename))
    }
}

if artworkOutURL.pathExtension.lowercased() == "png", let flatPNG = renderFlatSourceArtwork(pixelSize: 1024) {
    try flatPNG.write(to: artworkOutURL)
}

if CommandLine.arguments.count >= 4, let previewPNG = renderMacOSIcon(pixelSize: 512) {
    try previewPNG.write(to: URL(fileURLWithPath: CommandLine.arguments[3]))
}
