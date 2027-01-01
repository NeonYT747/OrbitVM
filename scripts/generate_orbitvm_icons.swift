import AppKit
import CoreGraphics
import Foundation
import ImageIO

func color(_ hex: UInt32, alpha: CGFloat = 1) -> CGColor {
    CGColor(red: CGFloat((hex >> 16) & 255) / 255,
            green: CGFloat((hex >> 8) & 255) / 255,
            blue: CGFloat(hex & 255) / 255,
            alpha: alpha)
}

func gradient(_ colors: [CGColor], locations: [CGFloat]? = nil) -> CGGradient {
    CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
               colors: colors as CFArray,
               locations: locations)!
}

func renderIcon(to path: String, variant: String) throws {
    let size = 1024
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                            bytesPerRow: size * 4, space: colorSpace,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let accent: CGColor = variant == "tcti" ? color(0x24D6C5) : color(0x55B9FF)
    let secondary: CGColor = variant == "tcti" ? color(0x347DFF) : color(0x9B62FF)

    context.drawRadialGradient(
        gradient([color(0x172B61), color(0x080D25), color(0x030611)]),
        startCenter: CGPoint(x: 510, y: 620), startRadius: 10,
        endCenter: CGPoint(x: 510, y: 500), endRadius: 760,
        options: [.drawsAfterEndLocation]
    )

    // Distant stars.
    let stars: [(CGFloat, CGFloat, CGFloat)] = [
        (115, 835, 3), (205, 710, 2), (830, 840, 3), (900, 650, 2),
        (120, 310, 2), (870, 240, 3), (720, 105, 2), (300, 160, 2),
        (550, 900, 2), (945, 470, 2), (420, 820, 2), (70, 570, 2)
    ]
    context.setFillColor(color(0xD6EEFF, alpha: 0.8))
    for (x, y, radius) in stars {
        context.fillEllipse(in: CGRect(x: x, y: y, width: radius * 2, height: radius * 2))
    }

    // Rear orbit.
    context.saveGState()
    context.translateBy(x: 512, y: 505)
    context.rotate(by: -0.42)
    context.setLineWidth(18)
    context.setStrokeColor(secondary)
    context.addEllipse(in: CGRect(x: -420, y: -170, width: 840, height: 340))
    context.strokePath()
    context.restoreGState()

    // Planet with a luminous limb.
    let planet = CGRect(x: 235, y: 245, width: 554, height: 554)
    context.saveGState()
    context.addEllipse(in: planet)
    context.clip()
    context.drawRadialGradient(
        gradient([color(0xB9F5FF), accent, color(0x1550A8), color(0x10143D)]),
        startCenter: CGPoint(x: 390, y: 700), startRadius: 4,
        endCenter: CGPoint(x: 520, y: 515), endRadius: 410,
        options: [.drawsAfterEndLocation]
    )
    context.setFillColor(color(0x071A46, alpha: 0.34))
    let land = CGMutablePath()
    land.move(to: CGPoint(x: 420, y: 715))
    land.addCurve(to: CGPoint(x: 610, y: 610), control1: CGPoint(x: 490, y: 680), control2: CGPoint(x: 560, y: 740))
    land.addCurve(to: CGPoint(x: 670, y: 470), control1: CGPoint(x: 700, y: 570), control2: CGPoint(x: 630, y: 500))
    land.addCurve(to: CGPoint(x: 480, y: 390), control1: CGPoint(x: 610, y: 400), control2: CGPoint(x: 520, y: 360))
    land.addCurve(to: CGPoint(x: 360, y: 540), control1: CGPoint(x: 420, y: 410), control2: CGPoint(x: 340, y: 460))
    land.closeSubpath()
    context.addPath(land)
    context.fillPath()
    context.restoreGState()

    context.setLineWidth(10)
    context.setStrokeColor(color(0xB8F4FF, alpha: 0.75))
    context.strokeEllipse(in: planet.insetBy(dx: 4, dy: 4))

    // Foreground orbital arc and satellite.
    context.saveGState()
    context.translateBy(x: 512, y: 505)
    context.rotate(by: -0.42)
    let orbit = CGMutablePath()
    orbit.addArc(center: .zero, radius: 420, startAngle: .pi * 0.08, endAngle: .pi * 0.92, clockwise: false)
    context.addPath(orbit)
    context.setLineWidth(24)
    context.setLineCap(.round)
    context.setStrokeColor(accent)
    context.strokePath()
    context.restoreGState()

    context.setFillColor(color(0xFFFFFF))
    context.setShadow(offset: .zero, blur: 24, color: accent)
    context.fillEllipse(in: CGRect(x: 820, y: 610, width: 44, height: 44))
    context.setShadow(offset: .zero, blur: 0, color: nil)

    let image = context.makeImage()!
    let url = URL(fileURLWithPath: path)
    let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else {
        throw NSError(domain: "OrbitVMIcon", code: 1)
    }
}

let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let set = root.appendingPathComponent("Platform/Assets.xcassets/AppIcon.appiconset", isDirectory: true)
try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
try renderIcon(to: set.appendingPathComponent("Icon.png").path, variant: "jit")
try renderIcon(to: set.appendingPathComponent("Icon_dark.png").path, variant: "tcti")
print("Generated OrbitVM JIT and dark appearance icons.")
