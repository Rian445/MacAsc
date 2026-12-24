import SwiftUI

// Building blocks shared by every page. Each one adapts to Glass and the dotted themes.

// MARK: - Buttons

/// Small toolbar button. `tint` fills it in Glass; the dotted themes invert it instead.
struct ChipButton: View {
    let title: String
    let icon: String
    var isActive = false
    var tint: Color = .blue
    let action: () -> Void
    
    @State private var isHovered = false
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                Text(title)
            }
            .font(DS.mono(9, .bold))
            .lineLimit(1)
            .fixedSize()
            .foregroundColor(isActive ? DS.onAccent : DS.ink)
            .padding(.vertical, 5)
            .padding(.horizontal, 8)
            .background(isActive ? DS.accent(tint) : DS.color(.white.opacity(isHovered ? 0.16 : 0.09), isHovered ? DS.border : DS.card))
            .cornerRadius(DS.size(6, 4))
            .dottedOutline(radius: 4, color: isActive ? DS.ink : DS.border)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

/// Square icon button used at the end of a row
struct RowIconButton: View {
    let icon: String
    let help: String
    var tint: Color = .white
    /// Filled while enabled, for a row's main action
    var isFilled = false
    let action: () -> Void
    
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false
    
    private var showsFill: Bool { isFilled && isEnabled }
    
    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(DS.mono(9, .bold))
                .foregroundColor(showsFill ? DS.onAccent : DS.accent(tint))
                .frame(width: 22, height: 22)
                .background(showsFill ? DS.accent(tint) : DS.color(tint.opacity(isHovered ? 0.28 : 0.13), isHovered ? DS.border : DS.paper))
                .cornerRadius(DS.size(6, 4))
                .dottedOutline(radius: 4, color: showsFill ? DS.ink : DS.border)
                .opacity(isEnabled ? 1 : 0.35)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(help)
        .accessibilityLabel(help)
    }
}

/// Full-width button. Secondary buttons are outlined instead of filled.
struct WideButton: View {
    let title: String
    var icon: String? = nil
    var isPrimary = true
    var tint: Color = .blue
    let action: () -> Void
    
    @Environment(\.isEnabled) private var isEnabled
    
    private var isFilled: Bool { isPrimary && isEnabled }
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon { Image(systemName: icon) }
                Text(title)
            }
            .font(DS.mono(11, .bold))
            .lineLimit(1)
            .foregroundColor(isFilled ? DS.onAccent : DS.ink)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(isFilled ? DS.accent(tint) : DS.color(.white.opacity(isPrimary ? 0.06 : 0.12), isPrimary ? DS.paper : DS.card))
            .cornerRadius(6)
            .dottedOutline(radius: 6, color: isFilled ? DS.ink : DS.border)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Labels

/// Page section heading with an optional count and trailing controls
struct SectionHeader<Trailing: View>: View {
    let title: String
    var count: Int?
    let trailing: Trailing
    
    init(_ title: String, count: Int? = nil, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.count = count
        self.trailing = trailing()
    }
    
    var body: some View {
        HStack(spacing: 6) {
            Text(title)
                .font(DS.mono(12, .semibold))
                .foregroundColor(DS.ink)
                .lineLimit(1)
            if let count {
                Text("\(count)")
                    .font(DS.mono(10, .semibold))
                    .foregroundColor(DS.muted)
            }
            Spacer(minLength: 4)
            trailing
        }
        .padding(.leading, 2)
    }
}

extension SectionHeader where Trailing == EmptyView {
    init(_ title: String, count: Int? = nil) {
        self.init(title, count: count) { EmptyView() }
    }
}

/// Small tag, such as a command's window tag or a timer's status
struct Badge: View {
    let text: String
    let icon: String
    let tint: Color
    
    var body: some View {
        HStack(spacing: 2) {
            Image(systemName: icon)
                .font(DS.mono(7))
            Text(text)
                .font(DS.mono(8, .bold))
                .lineLimit(1)
        }
        .padding(.horizontal, 5)
        .padding(.vertical, 1.5)
        .foregroundColor(DS.accent(tint))
        .background(DS.color(tint.opacity(0.18), DS.paper))
        .cornerRadius(4)
        .dottedOutline(radius: 4, color: DS.border)
    }
}

/// Icon in a rounded tile at the start of a row
struct IconTile: View {
    let icon: String
    let tint: Color
    var isFilled = false
    
    var body: some View {
        Image(systemName: icon)
            .font(DS.mono(11))
            .foregroundColor(isFilled ? DS.onAccent : DS.accent(tint))
            .frame(width: 28, height: 28)
            .background(isFilled ? DS.accent(tint) : DS.color(tint.opacity(0.15), DS.paper))
            .cornerRadius(DS.size(7, 5))
            .dottedOutline(radius: 5, color: isFilled ? DS.ink : DS.border)
    }
}

/// Icon, name and control on one line
struct SettingRow<Control: View>: View {
    let title: String
    let icon: String
    let control: Control
    
    init(_ title: String, icon: String, @ViewBuilder control: () -> Control) {
        self.title = title
        self.icon = icon
        self.control = control()
    }
    
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(DS.mono(11))
                .foregroundColor(DS.muted)
                .frame(width: 18)
            Text(title)
                .font(DS.mono(11, .medium))
                .foregroundColor(DS.ink)
                .lineLimit(1)
            Spacer(minLength: 4)
            control
        }
        .frame(minHeight: 22)
    }
}

/// Shown when a list has nothing in it
struct EmptyState: View {
    let icon: String
    let title: String
    let message: String
    
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(DS.mono(22))
                .foregroundColor(DS.muted)
            Text(title)
                .font(DS.mono(12, .semibold))
                .foregroundColor(DS.ink)
            Text(message)
                .font(DS.mono(10))
                .foregroundColor(DS.muted)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .padding(.horizontal, 12)
        .background(DS.color(Color.white.opacity(0.02), DS.card))
        .cornerRadius(DS.size(10, 6))
        .dottedOutline(radius: 6, color: DS.border)
    }
}

// MARK: - Containers

/// Bordered row that reacts to hovering and can be highlighted
private struct RowCard: ViewModifier {
    let isHighlighted: Bool
    let tint: Color
    @State private var isHovered = false
    
    func body(content: Content) -> some View {
        content
            .padding(8)
            .background(DS.color(.white.opacity(isHovered ? 0.09 : 0.04), DS.card))
            .cornerRadius(DS.radius)
            .overlay(
                RoundedRectangle(cornerRadius: DS.radius)
                    .strokeBorder(borderColor, lineWidth: DS.borderWidth)
            )
            .onHover { isHovered = $0 }
    }
    
    private var borderColor: Color {
        if isHighlighted { return DS.accent(tint.opacity(0.5)) }
        return DS.color(.white.opacity(isHovered ? 0.14 : 0.06), isHovered ? DS.inkMuted : DS.border)
    }
}

extension View {
    /// Card for one item in a list
    func rowCard(isHighlighted: Bool = false, tint: Color = .green) -> some View {
        modifier(RowCard(isHighlighted: isHighlighted, tint: tint))
    }
    
    /// Card that groups several controls
    func panelCard() -> some View {
        self
            .padding(12)
            .background(DS.color(Color.white.opacity(0.04), DS.card))
            .cornerRadius(DS.size(12, 6))
            .overlay(
                RoundedRectangle(cornerRadius: DS.size(12, 6))
                    .strokeBorder(DS.color(Color.white.opacity(0.06), DS.border), lineWidth: DS.borderWidth)
            )
    }
    
    /// Border and background of an input
    func inputBox() -> some View {
        self
            .padding(8)
            .foregroundColor(DS.ink)
            .background(DS.color(.white.opacity(0.06), DS.paper))
            .cornerRadius(6)
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(DS.color(.white.opacity(0.08), DS.border), lineWidth: DS.borderWidth)
            )
    }
    
    /// Text field in an input box
    func inputField() -> some View {
        textFieldStyle(.plain).inputBox()
    }
}
