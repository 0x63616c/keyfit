import SwiftUI
import UIKit

/// Switch "on" tint that keeps the white thumb visible in both appearances.
/// `.primary` turns white in Dark Mode, which hides the thumb against the track.
/// Light: near-black graphite (#1C1C1E). Dark: system gray (#636366).
extension Color {
    static let keyFitSwitchTint = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0x63 / 255, green: 0x63 / 255, blue: 0x66 / 255, alpha: 1)
            : UIColor(red: 0x1C / 255, green: 0x1C / 255, blue: 0x1E / 255, alpha: 1)
    })
}
import KeyFitCore

/// Minimalist monochrome geometric logo mark (morphed keycap 'k' silhouette).
struct KeyFitLogoMark: View {
    var size: CGFloat = 24

    var body: some View {
        Canvas { ctx, canvasSize in
            let w = canvasSize.width
            let h = canvasSize.height
            let leftPoly = Path { p in
                p.move(to: CGPoint(x: w * 0.12, y: h * 0.10))
                p.addLine(to: CGPoint(x: w * 0.44, y: h * 0.10))
                p.addLine(to: CGPoint(x: w * 0.40, y: h * 0.90))
                p.addLine(to: CGPoint(x: w * 0.12, y: h * 0.90))
                p.closeSubpath()
            }
            let topRight = Path { p in
                p.move(to: CGPoint(x: w * 0.52, y: h * 0.10))
                p.addLine(to: CGPoint(x: w * 0.88, y: h * 0.10))
                p.addLine(to: CGPoint(x: w * 0.72, y: h * 0.48))
                p.addLine(to: CGPoint(x: w * 0.48, y: h * 0.48))
                p.closeSubpath()
            }
            let botRight = Path { p in
                p.move(to: CGPoint(x: w * 0.48, y: h * 0.55))
                p.addLine(to: CGPoint(x: w * 0.76, y: h * 0.55))
                p.addLine(to: CGPoint(x: w * 0.88, y: h * 0.90))
                p.addLine(to: CGPoint(x: w * 0.46, y: h * 0.90))
                p.closeSubpath()
            }
            ctx.fill(leftPoly, with: .foreground)
            ctx.fill(topRight, with: .foreground)
            ctx.fill(botRight, with: .foreground)
        }
        .frame(width: size, height: size)
        .accessibilityLabel("KeyFit")
    }
}

struct RoundedPolygonShape: Shape {
    var vertices: [CGPoint]
    var cornerRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        Path(AdaptiveKeyboardUIView.roundedPolygonPath(points: vertices, cornerRadius: cornerRadius))
    }
}

struct AdaptiveKeyboardRepresentable: UIViewRepresentable {
    var profile: KeyboardProfile
    var useAdaptive: Bool
    var hapticsEnabled: Bool
    var onInsert: (String) -> Void
    var onDelete: () -> Void
    var onReturn: () -> Void
    var onProfileUpdated: (KeyboardProfile) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> AdaptiveKeyboardUIView {
        let view = AdaptiveKeyboardUIView(profile: profile)
        view.useAdaptive = useAdaptive
        view.hapticsEnabled = hapticsEnabled
        view.includeGlobe = false
        view.delegate = context.coordinator
        return view
    }

    func updateUIView(_ uiView: AdaptiveKeyboardUIView, context: Context) {
        context.coordinator.parent = self
        uiView.profile = profile
        uiView.useAdaptive = useAdaptive
        uiView.hapticsEnabled = hapticsEnabled
    }

    final class Coordinator: NSObject, AdaptiveKeyboardDelegate {
        var parent: AdaptiveKeyboardRepresentable

        init(parent: AdaptiveKeyboardRepresentable) {
            self.parent = parent
        }

        func keyboardDidInsertText(_ text: String) {
            parent.onInsert(text)
        }

        func keyboardDidDeleteBackward() {
            parent.onDelete()
        }

        func keyboardDidPressReturn() {
            parent.onReturn()
        }

        func keyboardDidRequestNextKeyboard() {}

        func keyboardDidUpdateProfile(_ profile: KeyboardProfile) {
            parent.onProfileUpdated(profile)
        }
    }
}
