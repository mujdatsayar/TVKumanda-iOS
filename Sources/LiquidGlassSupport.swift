import SwiftUI
import UIKit

enum TVPalette {
    static let bg = Color(red: 0.043, green: 0.047, blue: 0.071)         // #0B0C12
    static let surface = Color(red: 0.098, green: 0.106, blue: 0.145)   // #191B25
    static let surfaceElevated = Color(red: 0.133, green: 0.141, blue: 0.192) // #222431
    static let stroke = Color.white.opacity(0.09)
    static let accentViolet = Color(red: 0.545, green: 0.361, blue: 0.965) // #8B5CF6
    static let accentCyan = Color(red: 0.220, green: 0.741, blue: 0.973)   // #38BDF8
    static let accentPink = Color(red: 0.957, green: 0.247, blue: 0.369)   // #F43F5E
    static let accentGreen = Color(red: 0.204, green: 0.780, blue: 0.349)  // #34C759
}

enum Haptics {
    static func light() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
    static func medium() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }
    static func rigid() {
        UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
    }
    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
    static func error() {
        UINotificationFeedbackGenerator().notificationOccurred(.error)
    }
}

struct LiquidGlassContainer<Content: View>: View {
    let spacing: CGFloat
    @ViewBuilder let content: () -> Content

    init(spacing: CGFloat = 10, @ViewBuilder content: @escaping () -> Content) {
        self.spacing = spacing
        self.content = content
    }

    var body: some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) {
                content()
            }
        } else {
            content()
        }
        #else
        content()
        #endif
    }
}

extension View {
    @ViewBuilder
    func tvGlassCapsule(interactive: Bool = true, tintColor: Color? = nil) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            if let tintColor = tintColor {
                self.glassEffect(
                    interactive ? .regular.tint(tintColor).interactive() : .regular.tint(tintColor),
                    in: .capsule
                )
            } else {
                self.glassEffect(
                    interactive ? .regular.interactive() : .regular,
                    in: .capsule
                )
            }
        } else {
            self.fallbackTactileSurface(shape: Capsule(), tintColor: tintColor)
        }
        #else
        self.fallbackTactileSurface(shape: Capsule(), tintColor: tintColor)
        #endif
    }

    @ViewBuilder
    func tvGlassCard(cornerRadius: CGFloat = 22, interactive: Bool = false, tintColor: Color? = nil) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            if let tintColor = tintColor {
                self.glassEffect(
                    interactive ? .regular.tint(tintColor).interactive() : .regular.tint(tintColor),
                    in: shape
                )
            } else {
                self.glassEffect(
                    interactive ? .regular.interactive() : .regular,
                    in: shape
                )
            }
        } else {
            self.fallbackTactileSurface(shape: shape, tintColor: tintColor)
        }
        #else
        self.fallbackTactileSurface(shape: shape, tintColor: tintColor)
        #endif
    }

    @ViewBuilder
    private func fallbackTactileSurface<S: InsettableShape>(shape: S, tintColor: Color?) -> some View {
        self
            .background {
                ZStack {
                    shape.fill(TVPalette.surface.opacity(0.88))
                    shape.fill(.ultraThinMaterial.opacity(0.45))
                    if let tintColor = tintColor {
                        shape.fill(tintColor.opacity(0.22))
                    }
                }
            }
            .overlay {
                shape.strokeBorder(
                    LinearGradient(
                        colors: [.white.opacity(0.18), .white.opacity(0.04)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.9
                )
            }
            .clipShape(shape)
    }
}

struct TactilePressStyle: ButtonStyle {
    var highlightColor: Color = TVPalette.accentCyan

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(highlightColor.opacity(configuration.isPressed ? 0.28 : 0.0))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color.white.opacity(configuration.isPressed ? 0.75 : 0.0), lineWidth: 2)
            )
            .scaleEffect(configuration.isPressed ? 0.91 : 1.0)
            .animation(.spring(response: 0.16, dampingFraction: 0.7), value: configuration.isPressed)
    }
}
