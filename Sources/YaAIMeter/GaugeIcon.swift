import SwiftUI

/// Native reproduction of the app's gauge icon (Resources/gauge-icon.svg).
/// Drawn in the SVG's 24x24 unit space, scaled to fill the view, so it stays
/// crisp at any size and carries the cyan→purple→pink gradient.
struct GaugeIcon: View {
    var body: some View {
        Canvas { ctx, size in
            let s = min(size.width, size.height) / 24.0
            func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * s, y: y * s) }

            let gradient = GraphicsContext.Shading.linearGradient(
                Gradient(stops: [
                    .init(color: Color(red: 0x5D / 255, green: 0xE5 / 255, blue: 0xEC / 255), location: 0),
                    .init(color: Color(red: 0xB8 / 255, green: 0x45 / 255, blue: 0xC4 / 255), location: 0.5),
                    .init(color: Color(red: 0xFF / 255, green: 0x2E / 255, blue: 0x7E / 255), location: 1),
                ]),
                startPoint: p(3.5, 3.5),
                endPoint: p(20.5, 20.5)
            )

            // Gauge arc: center (12,12), radius 8, open at the bottom.
            // Built from explicit segments (139.1°→400.9°, over the top) to
            // avoid any ambiguity in addArc's clockwise interpretation.
            var arc = Path()
            let center = p(12, 12)
            let r = 8 * s
            let start = 139.1 * .pi / 180
            let end = 400.9 * .pi / 180
            let steps = 96
            for i in 0...steps {
                let t = start + (end - start) * Double(i) / Double(steps)
                let pt = CGPoint(x: center.x + r * cos(t), y: center.y + r * sin(t))
                if i == 0 { arc.move(to: pt) } else { arc.addLine(to: pt) }
            }
            ctx.stroke(arc, with: gradient,
                       style: StrokeStyle(lineWidth: 2.6 * s, lineCap: .round))

            // Needle.
            var needle = Path()
            needle.move(to: p(10.95, 13.42))
            needle.addLine(to: p(13.05, 14.58))
            needle.addLine(to: p(15.37, 7.87))
            needle.closeSubpath()
            ctx.fill(needle, with: gradient)

            // Hub.
            let hub = Path(ellipseIn: CGRect(x: (12 - 1.6) * s, y: (14 - 1.6) * s,
                                             width: 3.2 * s, height: 3.2 * s))
            ctx.fill(hub, with: gradient)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}
