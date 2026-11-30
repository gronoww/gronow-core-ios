import SwiftUI

/// Native iOS 26+ Liquid Glass modifiers with clean material fallbacks for iOS 17–18.
/// Never apply Liquid Glass inside ScrollView or List rows — use solid/material surfaces there.

extension View {
    @ViewBuilder
    func gronowGlassCapsule() -> some View {
        if #available(iOS 26, *) {
            self.glassEffect(.regular, in: .capsule)
        } else {
            self.background(.ultraThinMaterial, in: Capsule())
        }
    }

    @ViewBuilder
    func gronowGlassRect(cornerRadius: CGFloat = 18, interactive: Bool = false) -> some View {
        if #available(iOS 26, *) {
            if interactive {
                self.glassEffect(.regular.interactive(), in: .rect(cornerRadius: cornerRadius))
            } else {
                self.glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
            }
        } else {
            self.background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        }
    }

    @ViewBuilder
    func gronowGlassButton(prominent: Bool = false, tint: Color? = nil, cornerRadius: CGFloat = 14) -> some View {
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
    }

    @ViewBuilder
    func gronowBottomBar<BarContent: View>(@ViewBuilder content: @escaping () -> BarContent) -> some View {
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
        if #available(iOS 26, *) {
            GlassEffectContainer(spacing: spacing) {
                content()
            }
        } else {
            content()
        }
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
