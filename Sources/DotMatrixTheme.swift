import SwiftUI
import AppKit
import CoreText

/// Selectable app themes.
enum AppTheme: String, CaseIterable, Identifiable {
    case glass = "glass"
    case whiteDotted = "white_dotted"
    case blackDotted = "black_dotted"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .glass: return "Glass"
        case .whiteDotted: return "White Dots"
        case .blackDotted: return "Black Dots"
        }
    }

    /// White Dots is the light paper theme; Glass and Black Dots use dark system chrome.
    var colorScheme: ColorScheme {
        self == .whiteDotted ? .light : .dark
    }

    var usesDarkAppearance: Bool {
        self != .whiteDotted
    }

    /// Original Glass theme uses system SF fonts; dotted themes use pixel + mono fonts.
    var usesPixelFonts: Bool {
        self != .glass
    }

    var usesGlassBackdrop: Bool {
        self == .glass
    }
}

private struct DSPalette {
    let paper: Color
    let card: Color
    let ink: Color
    let onInk: Color
    let inkSecondary: Color
    let inkMuted: Color
    let border: Color
    let shadow: Color
    let dot: Color
}

/// Dot-Matrix design system for Mac ASC.
/// Supports three themes: Glass (classic dark translucent), White Dots (paper/ink) and
/// Black Dots (inverted ink/paper). Two font families: Silkscreen pixel display for
/// dotted themes and system SF for Glass; JetBrains Mono body for dotted themes.
enum DS {

    /// Active theme. Updated by StorageViewModel and read by every token below.
    static var currentTheme: AppTheme = .whiteDotted

    // MARK: - Fonts

    private static var fontsRegistered = false

    static func registerFonts() {
        guard !fontsRegistered else { return }
        fontsRegistered = true

        var dirs: [URL] = []
        if let res = Bundle.main.resourceURL {
            dirs.append(res.appendingPathComponent("Fonts", isDirectory: true))
        }
        dirs.append(URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("Resources/Fonts", isDirectory: true))
        if let exe = Bundle.main.executableURL?.deletingLastPathComponent() {
            dirs.append(exe.appendingPathComponent("Resources/Fonts", isDirectory: true))
        }

        for dir in dirs {
            guard let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else { continue }
            for file in files where file.pathExtension.lowercased() == "ttf" {
                CTFontManagerRegisterFontsForURL(file as CFURL, .process, nil)
            }
        }
    }

    private static func hasFont(_ name: String, size: CGFloat) -> Bool {
        registerFonts()
        return NSFont(name: name, size: size) != nil
    }

    /// Pixel display font — Silkscreen for dotted themes, system SF for Glass.
    static func pixel(_ size: CGFloat, bold: Bool = false) -> Font {
        guard currentTheme.usesPixelFonts else {
            return .system(size: size, weight: bold ? .bold : .semibold)
        }
        let name = bold ? "Silkscreen-Bold" : "Silkscreen-Regular"
        if hasFont(name, size: size) {
            return .custom(name, fixedSize: size)
        }
        return .system(size: size, weight: bold ? .bold : .regular, design: .monospaced)
    }

    /// Monospace body font — JetBrains Mono for dotted themes, system SF for Glass.
    static func mono(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        guard currentTheme.usesPixelFonts else {
            return .system(size: size, weight: weight)
        }
        let name: String
        switch weight {
        case .bold, .heavy, .black: name = "JetBrainsMono-Bold"
        case .semibold: name = "JetBrainsMono-SemiBold"
        case .medium: name = "JetBrainsMono-Medium"
        default: name = "JetBrainsMono-Regular"
        }
        if hasFont(name, size: size) {
            return .custom(name, fixedSize: size)
        }
        return .system(size: size, weight: weight, design: .monospaced)
    }

    // MARK: - Palette

    private static func rgb(_ hex: UInt32, alpha: CGFloat = 1) -> Color {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        return Color(.sRGB, red: r, green: g, blue: b, opacity: Double(alpha))
    }

    private static var palette: DSPalette {
        switch currentTheme {
        case .whiteDotted:
            return DSPalette(
                paper: rgb(0xF5F4F0),
                card: rgb(0xFAF9F6),
                ink: rgb(0x10100F),
                onInk: rgb(0xF5F4F0),
                inkSecondary: rgb(0x2B2B29),
                inkMuted: rgb(0x575753),
                border: rgb(0xDCDAD3),
                shadow: rgb(0x10100F, alpha: 0.18),
                dot: rgb(0xDCDAD3)
            )
        case .blackDotted:
            return DSPalette(
                paper: rgb(0x111110),
                card: rgb(0x191917),
                ink: rgb(0xF2F1EC),
                onInk: rgb(0x111110),
                inkSecondary: rgb(0xC9C8C2),
                inkMuted: rgb(0x93928B),
                border: rgb(0x2C2C29),
                shadow: rgb(0x000000, alpha: 0.45),
                dot: rgb(0x2C2C29)
            )
        case .glass:
            return DSPalette(
                paper: Color.white.opacity(0.07),
                card: Color.white.opacity(0.045),
                ink: Color.white,
                onInk: rgb(0x101014),
                inkSecondary: Color.white.opacity(0.86),
                inkMuted: Color.white.opacity(0.56),
                border: Color.white.opacity(0.12),
                shadow: Color.black.opacity(0.45),
                dot: Color.clear
            )
        }
    }

    static var paper: Color { palette.paper }
    static var card: Color { palette.card }
    static var ink: Color { palette.ink }
    /// Foreground color to use on top of `ink`-filled (inverted) controls.
    static var onInk: Color { palette.onInk }
    static var inkSecondary: Color { palette.inkSecondary }
    static var inkMuted: Color { palette.inkMuted }
    static var border: Color { palette.border }
    static var shadow: Color { palette.shadow }
    static var dot: Color { palette.dot }

    // MARK: - AppKit bridges (NSTextView / NSTextField)

    private static func nsRGB(_ hex: UInt32, alpha: CGFloat = 1) -> NSColor {
        let r = CGFloat((hex >> 16) & 0xFF) / 255.0
        let g = CGFloat((hex >> 8) & 0xFF) / 255.0
        let b = CGFloat(hex & 0xFF) / 255.0
        return NSColor(srgbRed: r, green: g, blue: b, alpha: alpha)
    }

    static var nsInk: NSColor {
        switch currentTheme {
        case .whiteDotted: return nsRGB(0x10100F)
        case .blackDotted: return nsRGB(0xF2F1EC)
        case .glass: return NSColor.white
        }
    }

    static var nsInkMuted: NSColor {
        switch currentTheme {
        case .whiteDotted: return nsRGB(0x575753)
        case .blackDotted: return nsRGB(0x93928B)
        case .glass: return NSColor.white.withAlphaComponent(0.56)
        }
    }

    static var nsPaper: NSColor {
        switch currentTheme {
        case .whiteDotted: return nsRGB(0xF5F4F0)
        case .blackDotted: return nsRGB(0x111110)
        case .glass: return NSColor.white.withAlphaComponent(0.07)
        }
    }

    static func nsMono(_ size: CGFloat, bold: Bool = false) -> NSFont {
        guard currentTheme.usesPixelFonts else {
            return NSFont.systemFont(ofSize: size, weight: bold ? .bold : .regular)
        }
        registerFonts()
        let name = bold ? "JetBrainsMono-Bold" : "JetBrainsMono-Regular"
        return NSFont(name: name, size: size) ?? NSFont.monospacedSystemFont(ofSize: size, weight: bold ? .bold : .regular)
    }

    // MARK: - Metrics

    static let radius: CGFloat = 6
    static let borderWidth: CGFloat = 1.5
}

// MARK: - Reusable dot-matrix chrome

/// Site-style dashed rule (4px dash / 4px gap) used for in-card separators.
struct DSDashedRule: View {
    var color: Color = DS.border
    var body: some View {
        GeometryReader { geo in
            Path { p in
                p.move(to: CGPoint(x: 0, y: 0.5))
                p.addLine(to: CGPoint(x: geo.size.width, y: 0.5))
            }
            .stroke(color, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
        }
        .frame(height: 1)
    }
}

/// Halftone dot field used as the app's paper backdrop (dotted themes).
struct DotGridBackground: View {
    var pitch: CGFloat = 10
    var dotSize: CGFloat = 1.0

    var body: some View {
        Canvas { context, size in
            let color = GraphicsContext.Shading.color(DS.dot)
            var y: CGFloat = pitch / 2
            while y < size.height {
                var x: CGFloat = pitch / 2
                while x < size.width {
                    let rect = CGRect(x: x - dotSize / 2, y: y - dotSize / 2, width: dotSize, height: dotSize)
                    context.fill(Path(ellipseIn: rect), with: color)
                    x += pitch
                }
                y += pitch
            }
        }
        .allowsHitTesting(false)
    }
}

extension View {
    /// Flat card: `bg-card`, 1.5px ink border, 6px radius.
    func dsCard(_ radius: CGFloat = DS.radius, fill: Color = DS.card, border: Color = DS.border) -> some View {
        self
            .background(fill)
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(border, lineWidth: DS.borderWidth)
            )
    }

    /// Hard offset shadow used by the website's buttons/cards.
    func dsHardShadow(_ offset: CGFloat = 3) -> some View {
        self.shadow(color: DS.shadow, radius: 0, x: offset, y: offset)
    }
}

extension View {
    /// Inverted primary button surface.
    func dsPrimarySurface(_ radius: CGFloat = 5) -> some View {
        self
            .background(DS.ink)
            .foregroundColor(DS.onInk)
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(DS.ink, lineWidth: DS.borderWidth)
            )
    }
}

/// Root switcher: Glass theme renders the exact original pre-restyle UI;
/// dotted themes render the dot-matrix UI.
struct RootView: View {
    @ObservedObject var viewModel: StorageViewModel

    var body: some View {
        if viewModel.appTheme == .glass {
            LegacyDropdownView(viewModel: viewModel)
        } else {
            DropdownView(viewModel: viewModel)
        }
    }
}
