import AppKit

/// Draws the menu-bar item as a single NSImage so we control the level color
/// (SwiftUI Text in a MenuBarExtra label is forced monochrome). Layout: the text
/// sits on top with a thin filling bar underneath it (like a progress underline).
/// With no text (icon-only mode) it draws a standalone horizontal bar.
enum MenuBarIconRenderer {
    /// `text` carries its own per-run colors (e.g. % colored, time neutral). `color`
    /// is the bar's fill color (the usage level).
    static func image(text: NSAttributedString?, consumedFraction: Double, color: NSColor) -> NSImage {
        let frac = min(max(consumedFraction, 0), 1)

        guard let text else { return standaloneBar(frac: frac, color: color) }

        let textSize = text.size()
        let barH: CGFloat = 3
        let gap: CGFloat = 2
        let width = ceil(max(textSize.width, 18))
        let height = ceil(textSize.height + gap + barH)

        let img = NSImage(size: NSSize(width: width, height: height))
        img.lockFocus()

        // text on top (NSImage origin is bottom-left, so y is offset above the bar)
        text.draw(at: NSPoint(x: (width - textSize.width) / 2, y: barH + gap))

        // filling bar underneath
        drawBar(in: NSRect(x: 0, y: 0, width: width, height: barH), frac: frac, color: color)

        img.unlockFocus()
        img.isTemplate = false
        return img
    }

    private static func standaloneBar(frac: Double, color: NSColor) -> NSImage {
        let width: CGFloat = 24, height: CGFloat = 18, barH: CGFloat = 8
        let img = NSImage(size: NSSize(width: width, height: height))
        img.lockFocus()
        drawBar(in: NSRect(x: 0, y: (height - barH) / 2, width: width, height: barH), frac: frac, color: color)
        img.unlockFocus()
        img.isTemplate = false
        return img
    }

    private static func drawBar(in rect: NSRect, frac: Double, color: NSColor) {
        let radius = rect.height / 2
        let track = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
        color.withAlphaComponent(0.25).setFill()
        track.fill()
        guard frac > 0 else { return }
        let fillW = max(rect.height, rect.width * CGFloat(frac))
        let fillRect = NSRect(x: rect.minX, y: rect.minY, width: fillW, height: rect.height)
        let fill = NSBezierPath(roundedRect: fillRect, xRadius: radius, yRadius: radius)
        color.setFill()
        fill.fill()
    }
}
