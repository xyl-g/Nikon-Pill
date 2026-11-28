import SwiftUI

/// Crisp native vector-drawn Nikon Pill capsule logo (matches app icon at any DPI).
struct PillLogoView: View {
    var size: CGFloat = 42

    var body: some View {
        Canvas { ctx, sz in
            let w = sz.width
            let h = sz.height
            ctx.translateBy(x: w / 2, y: h / 2)
            ctx.rotate(by: .degrees(-45))

            let pillW = w * 0.80
            let pillH = h * 0.42
            let pillRect = CGRect(x: -pillW / 2, y: -pillH / 2, width: pillW, height: pillH)
            let capsule = Path(roundedRect: pillRect, cornerRadius: pillH / 2)

            // Soft drop shadow
            ctx.drawLayer { layer in
                layer.addFilter(.shadow(color: .black.opacity(0.18), radius: w * 0.06, x: 0, y: w * 0.03))
                layer.fill(capsule, with: .color(.white))
            }

            // Clip to capsule body and draw two-tone halves
            ctx.drawLayer { layer in
                layer.clip(to: capsule)

                // Left half: vibrant crimson red
                let leftRect = CGRect(x: -pillW / 2, y: -pillH / 2, width: pillW / 2, height: pillH)
                layer.fill(
                    Path(leftRect),
                    with: .linearGradient(
                        Gradient(colors: [
                            Color(red: 0.94, green: 0.25, blue: 0.22),
                            Color(red: 0.78, green: 0.11, blue: 0.14)
                        ]),
                        startPoint: CGPoint(x: 0, y: -pillH / 2),
                        endPoint: CGPoint(x: 0, y: pillH / 2)
                    )
                )

                // Right half: Nikon-inspired warm amber gold
                let rightRect = CGRect(x: 0, y: -pillH / 2, width: pillW / 2, height: pillH)
                layer.fill(
                    Path(rightRect),
                    with: .linearGradient(
                        Gradient(colors: [
                            Color(red: 1.00, green: 0.85, blue: 0.22),
                            Color(red: 0.93, green: 0.67, blue: 0.06)
                        ]),
                        startPoint: CGPoint(x: 0, y: -pillH / 2),
                        endPoint: CGPoint(x: 0, y: pillH / 2)
                    )
                )

                // Subtle seam divider
                let seam = Path(CGRect(x: -w * 0.008, y: -pillH / 2, width: w * 0.016, height: pillH))
                layer.fill(seam, with: .color(.black.opacity(0.12)))

                // Specular top gloss
                let glossRect = CGRect(
                    x: -pillW * 0.36,
                    y: -pillH * 0.34,
                    width: pillW * 0.72,
                    height: pillH * 0.22
                )
                layer.fill(
                    Path(roundedRect: glossRect, cornerRadius: glossRect.height / 2),
                    with: .color(.white.opacity(0.45))
                )
            }

            // Crisp hairline rim
            ctx.stroke(capsule, with: .color(.black.opacity(0.12)), lineWidth: max(0.8, w * 0.02))
        }
        .frame(width: size, height: size)
    }
}
