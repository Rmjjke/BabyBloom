import SwiftUI

// MARK: - BabyBloom Design System
// Soft lavender iOS — lavender/peach palette, soft shadows, rounded cards.
// ALL colors resolve through Asset Catalog colorsets (light + dark variants):
// re-theming the app = editing the colorsets, no code changes.

enum BBTheme {

    // MARK: Colors
    enum Colors {
        /// Deep violet — brand primary
        static let primary = Color("BBPrimary")
        /// Text and glyphs ON a BBPrimary fill: white in light, near-black in
        /// dark, where white on the lighter dark-mode primary fails contrast (G1).
        static let onPrimary = Color("BBOnPrimary")
        /// Soft peach — warm accent
        static let accent = Color("BBAccent")
        /// Text ON a BBAccent fill: near-black in both modes, since white on
        /// the light peach reads under 2:1.
        static let onAccent = Color("BBOnAccent")
        /// Lavender-white app background
        static let background = Color("BBBackground")
        /// Mint green — success
        static let success = Color("BBSuccess")
        /// Muted red — the one tint that means "raise this with someone".
        /// Deliberately rare: it belongs to the growth flags and to the tails of
        /// the percentile chart, and to nothing that is merely a count.
        static let alert = Color("BBAlert")
        /// White / dark surface
        static let surface = Color("BBSurface")
        static let textPrimary = Color("BBTextPrimary")
        static let textSecondary = Color("BBTextSecondary")

        // Semantic category tints
        static let feeding = Color("BBFeeding")
        static let sleep = Color("BBSleep")
        static let diaper = Color("BBDiaper")
        static let growth = Color("BBGrowth")
        static let events = Color("BBEvents")

        // Premium hero and widget gradient (violet → lighter violet), one value
        // in light and dark: white words read 4.67:1 or more on every point of it
        static let premiumGradient = LinearGradient(
            colors: [Color("BBGradientStart"), Color("BBGradientEnd")],
            startPoint: .topLeading, endPoint: .bottomTrailing
        )
    }

    // MARK: Typography
    // Type scale: straight SF Pro (semibold, not bold) for headers; rounded for body;
    // rounded + monospacedDigit for metrics/timers so digits don't jump.
    enum Typography {
        /// The app's Dynamic Type ceiling, in the ONE place that decides it.
        /// AX2 is a deliberate MVP compromise: full AX5 would demand per-screen
        /// relayout across the app. `BabyBloomApp` reads `maxDynamicTypeSize`
        /// from this same constant, so the SwiftUI cap and the font cap below
        /// cannot drift apart again — which is exactly how they drifted before.
        static let maxContentSizeCategory: UIContentSizeCategory = .accessibilityLarge

        /// The SwiftUI face of `maxContentSizeCategory`. Views may branch on
        /// `dynamicTypeSize` for LAYOUT, so the environment must agree with the
        /// point sizes the fonts actually get.
        static let maxDynamicTypeSize: DynamicTypeSize =
            DynamicTypeSize(maxContentSizeCategory) ?? .accessibility2

        // `UITraitCollection(mutations:)` would read better, but its closure is
        // main-actor-isolated and these helpers are called from nonisolated code
        // too. This initializer is not deprecated — only `traitsFrom:` is.
        private static let capTraits =
            UITraitCollection(preferredContentSizeCategory: maxContentSizeCategory)

        /// Point size for the type-scale value `size`, scaled for Dynamic Type and
        /// clamped to `maxContentSizeCategory`.
        ///
        /// The `min` IS the cap. `UIFontMetrics.scaledValue(for:)` — the form
        /// with no trait collection — reads the DEVICE content size and ignores
        /// the SwiftUI environment, so `.dynamicTypeSize(...)` never constrained
        /// these fonts: at AX5 a card measured 774pt against 442pt at AX2.
        /// Scaling is monotonic in the category, so the smaller of "what the
        /// device asks for" and "what AX2 gives" caps growth while leaving
        /// everything at or below AX2 pixel-identical.
        ///
        /// `category` is the test seam — the device size cannot be moved from
        /// inside a test process. Production passes nil and reads the device.
        static func scaledPointSize(_ size: CGFloat,
                                    relativeTo style: UIFont.TextStyle,
                                    for category: UIContentSizeCategory? = nil) -> CGFloat {
            let metrics = UIFontMetrics(forTextStyle: style)
            let requested: CGFloat
            if let category {
                requested = metrics.scaledValue(
                    for: size,
                    compatibleWith: UITraitCollection(preferredContentSizeCategory: category)
                )
            } else {
                requested = metrics.scaledValue(for: size)
            }
            return min(requested, metrics.scaledValue(for: size, compatibleWith: capTraits))
        }

        /// Dynamic-Type-aware system font. `size`/`weight`/`design` are the type-scale
        /// values (unchanged); the point size is scaled for the user's Content Size
        /// setting and capped at `maxContentSizeCategory`. At the standard "Large"
        /// setting the scale factor is 1.0, so rendering is pixel-identical to the
        /// fixed-size type scale. `category` is `scaledPointSize`'s test seam.
        static func scaled(_ size: CGFloat,
                           relativeTo style: UIFont.TextStyle,
                           weight: Font.Weight,
                           design: Font.Design = .rounded,
                           for category: UIContentSizeCategory? = nil) -> Font {
            .system(size: scaledPointSize(size, relativeTo: style, for: category),
                    weight: weight, design: design)
        }

        /// The tracking of a style tuned for SF's Latin, in the app's language.
        /// Chinese, Japanese and Korean glyphs sit in full-width boxes that
        /// carry their own spacing, so any tracking there only crowds or
        /// spreads them; Latin and Cyrillic keep the tuned value.
        static func tracking(_ latin: CGFloat,
                             for language: SupportedLanguage = LocalizationManager.shared.language) -> CGFloat {
            switch language {
            case .ja, .ko, .zhHant: 0
            default: latin
            }
        }

        static func largeTitle(_ text: String) -> Text {
            Text(text)
                .font(scaled(30, relativeTo: .title1, weight: .semibold, design: .default))
                .tracking(tracking(-0.4))
        }
        static func title1(_ text: String) -> Text {
            Text(text)
                .font(scaled(26, relativeTo: .title2, weight: .semibold, design: .default))
                .tracking(tracking(-0.3))
        }
        static func title2(_ text: String) -> Text {
            Text(text)
                .font(scaled(21, relativeTo: .title3, weight: .semibold, design: .default))
                .tracking(tracking(-0.2))
        }
        static func title3(_ text: String) -> Text {
            Text(text).font(scaled(18, relativeTo: .headline, weight: .semibold, design: .default))
        }
        static func body(_ text: String) -> Text {
            Text(text).font(scaled(17, relativeTo: .body, weight: .regular, design: .rounded))
        }
        static func bodyEmphasized(_ text: String) -> Text {
            Text(text).font(scaled(17, relativeTo: .body, weight: .medium, design: .rounded))
        }
        static func callout(_ text: String) -> Text {
            Text(text).font(scaled(16, relativeTo: .callout, weight: .regular, design: .rounded))
        }
        static func caption(_ text: String) -> Text {
            Text(text)
                .font(scaled(12, relativeTo: .caption1, weight: .medium, design: .rounded))
                .tracking(tracking(0.3))
        }
        /// Large KPI digits — rounded, monospaced so values don't shift width.
        static func metric(_ text: String) -> Text {
            Text(text)
                .font(scaled(28, relativeTo: .title2, weight: .semibold, design: .rounded))
                .monospacedDigit()
        }
        /// Small metric digits (inline totals, secondary stats).
        static func metricSmall(_ text: String) -> Text {
            Text(text)
                .font(scaled(17, relativeTo: .body, weight: .semibold, design: .rounded))
                .monospacedDigit()
        }
    }

    // MARK: Spacing
    enum Spacing {
        static let xs: CGFloat = 4
        static let sm: CGFloat = 8
        static let md: CGFloat = 16
        static let lg: CGFloat = 24
        static let xl: CGFloat = 32
        static let xxl: CGFloat = 48
    }

    // MARK: Radius
    enum Radius {
        static let sm: CGFloat = 12
        static let md: CGFloat = 16
        static let lg: CGFloat = 24
        static let xl: CGFloat = 32
        static let pill: CGFloat = 999
    }

    // MARK: Shadow
    // Depth system: tinted, diffuse shadows in the brand hue instead of flat
    // black — reads softer and more premium. Button shadow toned right down so it
    // no longer glows like a lantern (especially in dark mode).
    enum Shadow {
        static let soft = ShadowConfig(color: Colors.primary.opacity(0.14), radius: 28, x: 0, y: 12)
        static let card = ShadowConfig(color: Colors.primary.opacity(0.10), radius: 20, x: 0, y: 8)
        static let button = ShadowConfig(color: Colors.primary.opacity(0.18), radius: 10, x: 0, y: 4)
    }

    struct ShadowConfig {
        let color: Color
        let radius: CGFloat
        let x: CGFloat
        let y: CGFloat
    }
}

// MARK: - Color Extension
extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3:
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6:
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8:
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (1, 1, 1, 0)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}

// MARK: - View Modifiers

/// Elevated surface (level 1): white/dark card with a tinted diffuse shadow and a
/// 1px inner highlight along the top edge so it catches light like a real object.
/// The highlight is bright in light mode (white@0.5) and whisper-soft in dark
/// (white@0.08) so it hints at an edge without glowing.
struct BBCardModifier: ViewModifier {
    var padding: CGFloat = BBTheme.Spacing.md
    var radius: CGFloat = BBTheme.Radius.md
    @Environment(\.colorScheme) private var colorScheme

    private var highlightColor: Color {
        colorScheme == .dark ? Color.white.opacity(0.08) : Color.white.opacity(0.5)
    }

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(BBTheme.Colors.surface)
            .cornerRadius(radius)
            .overlay(
                RoundedRectangle(cornerRadius: radius)
                    .strokeBorder(highlightColor, lineWidth: 1)
                    .blendMode(.overlay)
            )
            .shadow(
                color: BBTheme.Shadow.card.color,
                radius: BBTheme.Shadow.card.radius,
                x: BBTheme.Shadow.card.x,
                y: BBTheme.Shadow.card.y
            )
    }
}

/// Tonal surface (level 0): a flat wash of the category tint with no shadow and no
/// border. Reads as a grouped/secondary surface that sits *into* the page rather
/// than floating above it — used for at-a-glance stat tiles and quick-add tiles.
struct BBCardTonalModifier: ViewModifier {
    let tint: Color
    var padding: CGFloat = BBTheme.Spacing.md

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(tint.opacity(0.08))
            .cornerRadius(BBTheme.Radius.lg)
    }
}

/// Bare row: vertical padding only, no fill/shadow — designed to sit inside a
/// grouped container with Dividers between rows.
struct BBBareRowModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.vertical, BBTheme.Spacing.sm)
    }
}

struct BBGlassModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(.ultraThinMaterial)
            .cornerRadius(BBTheme.Radius.md)
            .shadow(
                color: BBTheme.Shadow.soft.color,
                radius: BBTheme.Shadow.soft.radius,
                x: BBTheme.Shadow.soft.x,
                y: BBTheme.Shadow.soft.y
            )
    }
}

extension View {
    func bbCard(padding: CGFloat = BBTheme.Spacing.md, radius: CGFloat = BBTheme.Radius.md) -> some View {
        modifier(BBCardModifier(padding: padding, radius: radius))
    }

    /// Tonal (flat, tinted, shadowless) surface — see `BBCardTonalModifier`.
    func bbCardTonal(_ tint: Color, padding: CGFloat = BBTheme.Spacing.md) -> some View {
        modifier(BBCardTonalModifier(tint: tint, padding: padding))
    }

    /// Bare row (vertical padding only) — see `BBBareRowModifier`.
    func bbBareRow() -> some View {
        modifier(BBBareRowModifier())
    }

    func bbGlass() -> some View {
        modifier(BBGlassModifier())
    }

    func bbShadow(_ config: BBTheme.ShadowConfig) -> some View {
        shadow(color: config.color, radius: config.radius, x: config.x, y: config.y)
    }

    /// A selected tile's or chip's primary border, 1.5 pt wide and drawn
    /// outside its fill: the inner edge on the fill's edge, the corners
    /// concentric with the fill's. Drawn inside, it covered the fill's outer
    /// 1.5 pt, and with Bold Text a word that fills its tile on a 320-pt
    /// phone («Izquierdo» with its glyph, «Смешанное») ran under it. As an
    /// overlay it takes no room, so a tile is laid out the same selected or
    /// not; the gaps between tiles, 8 pt or more, keep 6.5. Apply it after
    /// `bbShadow`, so the shadow keeps the fill's outline.
    ///
    /// The ring is the tile's only sign of its choice, so it also carries
    /// the Selected trait VoiceOver reads; the button the tile labels takes
    /// it as its own.
    func bbSelectedBorder(_ selected: Bool, shape: BBSelectionShape = .tile) -> some View {
        let width: CGFloat = 1.5
        let color = selected ? BBTheme.Colors.primary : Color.clear
        return overlay {
            switch shape {
            case .tile:
                RoundedRectangle(cornerRadius: BBTheme.Radius.md + width)
                    .strokeBorder(color, lineWidth: width)
                    .padding(-width)
            case .capsule:
                Capsule()
                    .strokeBorder(color, lineWidth: width)
                    .padding(-width)
            }
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// A sheet's title: in the bar between its glyph buttons up to Large, and
    /// otherwise (above Large, or at every size with `.content`) the
    /// content's first line, `BBSheetHeading`, which the sheet puts first in
    /// its content with the same placement. The two go together: the modifier
    /// alone leaves no title where the bar has none, the heading alone shows
    /// it twice.
    ///
    /// In the bar the title is one line and shrinks rather than truncate
    /// (the system title cut «Новое кормл…»), to 13/17 of its size, 13 pt at
    /// Large, the sheets' caption size: a title of at most 166 pt at 17 pt is
    /// whole at Large on a 320-pt phone. Above Large it would keep its Large
    /// size while the
    /// sheet's text grows (cut from xLarge on a 375-pt phone, 10–11 pt at
    /// xxxLarge on a 402-pt one), so there the bar shows no title: an empty
    /// principal item alone let the system draw the navigation title, cut.
    /// The heading carries the header trait for VoiceOver.
    func bbSheetTitle(_ title: String, placement: BBSheetTitlePlacement = .barUpToLarge) -> some View {
        modifier(BBSheetTitle(title: title, placement: placement))
    }
}

/// The outline `bbSelectedBorder` follows: a tile filled with `Radius.md`
/// corners, or a pill.
enum BBSelectionShape {
    case tile
    case capsule
}

/// Where a sheet's title stands; `bbSheetTitle` and `BBSheetHeading` take the
/// same one.
enum BBSheetTitlePlacement {
    /// In the bar up to Large, the content's first line above it.
    case barUpToLarge
    /// The content's first line at every size, and no title in the bar: for a
    /// title no budget holds. One is a whole question; another is what the
    /// parent wrote, such as a medication's name, whose end is often where
    /// two names differ.
    case content

    func inBar(at size: DynamicTypeSize) -> Bool {
        self == .barUpToLarge && size <= .large
    }
}

private struct BBSheetTitle: ViewModifier {
    let title: String
    let placement: BBSheetTitlePlacement
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    func body(content: Content) -> some View {
        let inBar = placement.inBar(at: dynamicTypeSize)
        content
            .navigationTitle(inBar ? title : "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    if inBar {
                        Text(title)
                            .font(.headline)
                            .lineLimit(1)
                            .minimumScaleFactor(13.0 / 17.0)
                            .multilineTextAlignment(.center)
                            .accessibilityAddTraits(.isHeader)
                    }
                }
            }
    }
}

/// The sheet's title as the content's first line wherever the bar shows none;
/// takes the placement its sheet passes to `bbSheetTitle`.
struct BBSheetHeading: View {
    let title: String
    var placement: BBSheetTitlePlacement = .barUpToLarge
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if !placement.inBar(at: dynamicTypeSize) {
            BBTheme.Typography.title3(title)
                .foregroundStyle(BBTheme.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                // Leading in the sheets that centre their content too.
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
        }
    }
}
