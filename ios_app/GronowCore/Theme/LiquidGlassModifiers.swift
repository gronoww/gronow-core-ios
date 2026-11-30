import SwiftUI

/// Native iOS 26+ Liquid Glass modifiers (when compiled with Xcode 26 / Swift 6.2+ SDK)
/// with clean material fallbacks for Xcode 16 / iOS 17–18.
/// Never apply Liquid Glass inside ScrollView or List rows — use solid/material surfaces there.

extension View {
    @ViewBuilder
    func gronowGlassCapsule() -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26, *) {
            self.glassEffect(.regular, in: .capsule)
        } else {
            self.background(.ultraThinMaterial, in: Capsule())
        }
        #else
        self.background(.ultraThinMaterial, in: Capsule())
        #endif
    }

    @ViewBuilder
    func gronowGlassRect(cornerRadius: CGFloat = 18, interactive: Bool = false) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26, *) {
            if interactive {
                self.glassEffect(.regular.interactive(), in: .rect(cornerRadius: cornerRadius))
            } else {
                self.glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
            }
        } else {
            self.background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        }
        #else
        self.background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        #endif
    }

    @ViewBuilder
    func gronowGlassButton(prominent: Bool = false, tint: Color? = nil, cornerRadius: CGFloat = 14) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26, *) {
            if prominent {
                if let tint {
                    self.buttonStyle(.glassProminent)
                        .tint(tint)
                        .buttonBorderShape(.roundedRectangle(radius: cornerRadius))
                } else {
                    self.buttonStyle(.glassProminent)
                        .buttonBorderShape(.roundedRectangle(radius: cornerRadius))
                }
            } else {
                self.buttonStyle(.glass)
                    .buttonBorderShape(.roundedRectangle(radius: cornerRadius))
            }
        } else {
            fallbackButton(prominent: prominent, tint: tint, cornerRadius: cornerRadius)
        }
        #else
        fallbackButton(prominent: prominent, tint: tint, cornerRadius: cornerRadius)
        #endif
    }

    @ViewBuilder
    private func fallbackButton(prominent: Bool, tint: Color?, cornerRadius: CGFloat) -> some View {
        if prominent {
            if let tint {
                self.buttonStyle(.borderedProminent)
                    .tint(tint)
                    .buttonBorderShape(.roundedRectangle(radius: cornerRadius))
            } else {
                self.buttonStyle(.borderedProminent)
                    .buttonBorderShape(.roundedRectangle(radius: cornerRadius))
            }
        } else {
            self.buttonStyle(.bordered)
                .buttonBorderShape(.roundedRectangle(radius: cornerRadius))
        }
    }

    @ViewBuilder
    func gronowBottomBar<BarContent: View>(@ViewBuilder content: @escaping () -> BarContent) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26, *) {
            self.safeAreaBar(edge: .bottom) {
                content()
            }
        } else {
            self.safeAreaInset(edge: .bottom) {
                content()
                    .background(.ultraThinMaterial)
            }
        }
        #else
        self.safeAreaInset(edge: .bottom) {
            content()
                .background(.ultraThinMaterial)
        }
        #endif
    }
}

struct GronowGlassGroup<Content: View>: View {
    let spacing: CGFloat
    @ViewBuilder let content: () -> Content

    init(spacing: CGFloat = 12, @ViewBuilder content: @escaping () -> Content) {
        self.spacing = spacing
        self.content = content
    }

    var body: some View {
        #if compiler(>=6.2)
        if #available(iOS 26, *) {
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

/// Standard non-glass elevated card for use INSIDE ScrollView / List (respects iOS 26 Liquid Glass scroll rule).
struct GronowSurfaceCard<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}
