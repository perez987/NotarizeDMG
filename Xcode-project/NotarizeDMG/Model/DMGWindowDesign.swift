import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Design of the DMG window built through create-dmg's appdmg (see `CreateDMGNoBackground`).
///
/// The window has no background picture of its own: the "background" is a fully
/// transparent image that holds only a grey arrow from the app icon to the Applications
/// link. The Finder draws a white window behind a background picture, in Light and Dark
/// mode alike; the mid grey arrow reads well on it. Same design as Icns creator's
/// `Scripts/dmg-arrow.swift`.
enum DMGWindowDesign {
    // Layout in points; icon x/y are icon centres measured from the top left of the window
    // content. Icons sit high so that with Finder's path bar shown the icons and their
    // names still fit.
    static let windowWidth = 600
    static let windowHeight = 320
    static let iconSize = 128
    static let iconY = 105
    static let appX = 150
    static let applicationsX = 450

    // The arrow image covers only the top of the window (iconY + 60 points), so it never
    // makes the window scroll.
    static var arrowImageHeight: Int { iconY + 60 }

    private static let arrowGap = iconSize / 2 + 30
    private static let arrowLineWidth: CGFloat = 7
    private static let arrowHeadLength: CGFloat = 22

    /// Draws the transparent arrow image at `scale` (1 or 2).
    static func arrowImage(scale: Int) throws -> CGImage {
        let width = CGFloat(windowWidth)
        let height = CGFloat(arrowImageHeight)
        guard
            let space = CGColorSpace(name: CGColorSpace.sRGB),
            let ctx = CGContext(
                data: nil,
                width: windowWidth * scale,
                height: arrowImageHeight * scale,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        else {
            throw CocoaError(.fileWriteUnknown)
        }

        // Work in points with the origin at the top left, as the icons are placed.
        ctx.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
        ctx.translateBy(x: 0, y: height)
        ctx.scaleBy(x: 1, y: -1)
        ctx.clear(CGRect(x: 0, y: 0, width: width, height: height))

        let y = CGFloat(iconY)
        let fromX = CGFloat(appX + arrowGap)
        let toX = CGFloat(applicationsX - arrowGap)
        let head = arrowHeadLength * 0.75
        let tip = CGPoint(x: toX, y: y)

        let path = CGMutablePath()
        path.move(to: CGPoint(x: fromX, y: y))
        path.addLine(to: tip)
        path.move(to: CGPoint(x: toX - head, y: y - head))
        path.addLine(to: tip)
        path.addLine(to: CGPoint(x: toX - head, y: y + head))

        ctx.setStrokeColor(CGColor(srgbRed: 0.55, green: 0.55, blue: 0.57, alpha: 1))  // ≈ systemGray
        ctx.setLineWidth(arrowLineWidth)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.addPath(path)
        ctx.strokePath()

        guard let image = ctx.makeImage() else {
            throw CocoaError(.fileWriteUnknown)
        }
        return image
    }

    /// Writes `background.png` and `background@2x.png` into `directory` and returns the
    /// 1x URL. appdmg picks up the @2x file next to it and joins both into a Retina TIFF.
    @discardableResult
    static func writeArrowPNGs(to directory: URL) throws -> URL {
        let url1x = directory.appendingPathComponent("background.png")
        let url2x = directory.appendingPathComponent("background@2x.png")
        try writePNG(arrowImage(scale: 1), scale: 1, to: url1x)
        try writePNG(arrowImage(scale: 2), scale: 2, to: url2x)
        return url1x
    }

    private static func writePNG(_ image: CGImage, scale: Int, to url: URL) throws {
        guard
            let dest = CGImageDestinationCreateWithURL(
                url as CFURL,
                UTType.png.identifier as CFString,
                1,
                nil
            )
        else {
            throw CocoaError(.fileWriteUnknown)
        }
        // DPI tells the Finder the @2x image is Retina, not twice as large.
        let dpi = 72 * scale
        CGImageDestinationAddImage(
            dest,
            image,
            [kCGImagePropertyDPIWidth: dpi, kCGImagePropertyDPIHeight: dpi] as CFDictionary
        )
        guard CGImageDestinationFinalize(dest) else {
            throw CocoaError(.fileWriteUnknown)
        }
    }
}
