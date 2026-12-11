import SwiftUI

// MARK: - Palette

/// Paper, ink and a single accent colour. The accent appears only where something
/// needs attention or is switched on.
struct Palette {
    let paper: Color
    let card: Color
    let ink: Color
    let secondary: Color
    let tertiary: Color
    let hairline: Color
    let keyFill: Color
    let keyEdge: Color
    let keyShadow: Color
    let quietFill: Color
    let accent: Color
    /// Fill and text colour of the one prominent button.
    let accentFill: Color
    let onAccent: Color

    init(_ scheme: ColorScheme) {
        if scheme == .dark {
            paper = Color(hex: 0x1D1C1A)
            card = Color(hex: 0x282725)
            ink = Color(hex: 0xF3F1EC)
            secondary = Color(hex: 0xAAA69E)
            tertiary = Color(hex: 0x77736C)
            hairline = Color.white.opacity(0.09)
            keyFill = Color(hex: 0x383634)
            keyEdge = Color.white.opacity(0.12)
            keyShadow = Color.black.opacity(0.45)
            quietFill = Color.white.opacity(0.08)
            accent = Color(hex: 0xE08B6E)
            accentFill = Color(hex: 0xE08B6E)
            onAccent = Color(hex: 0x1D1C1A)
        } else {
            paper = Color(hex: 0xF6F4EF)
            card = Color.white
            ink = Color(hex: 0x21201E)
            secondary = Color(hex: 0x6E6A63)
            tertiary = Color(hex: 0x9E9A92)
            hairline = Color.black.opacity(0.08)
            keyFill = Color.white
            keyEdge = Color.black.opacity(0.13)
            keyShadow = Color.black.opacity(0.14)
            quietFill = Color.black.opacity(0.05)
            accent = Color(hex: 0xCC785C)
            accentFill = Color(hex: 0xB85C42)
            onAccent = Color.white
        }
    }
}

extension Palette {
    /// The paper colour as an AppKit colour, for the window behind the SwiftUI content.
    static let windowBackground = NSColor(name: nil) { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return NSColor(srgbRed: isDark ? 0x1D / 255 : 0xF6 / 255,
                       green: isDark ? 0x1C / 255 : 0xF4 / 255,
                       blue: isDark ? 0x1A / 255 : 0xEF / 255,
                       alpha: 1)
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: 1)
    }
}

// MARK: - Settings

struct SettingsView: View {
    static let width: CGFloat = 440

    @ObservedObject var model: SettingsModel
    /// The window that sheets attach to; nil in previews.
    var window: () -> NSWindow? = { nil }
    /// Reports the height the content needs, so that the window can follow it.
    var onHeightChange: (CGFloat) -> Void = { _ in }

    @Environment(\.colorScheme) private var scheme
    private var palette: Palette { Palette(scheme) }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            header
            section(Strings.shortcutSection) { shortcut }
            section(Strings.saveToSection) { folder }
            options
            footer
        }
        .padding(.horizontal, 28)
        .padding(.top, 14)
        .padding(.bottom, 18)
        .frame(width: Self.width)
        .fixedSize(horizontal: false, vertical: true)
        .background(GeometryReader { proxy in
            Color.clear.preference(key: ContentHeightKey.self, value: proxy.size.height)
        })
        .onPreferenceChange(ContentHeightKey.self, perform: onHeightChange)
        // Fill the window and stay at its top while the window catches up with a new height.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(palette.paper)
    }

    private var header: some View {
        HStack(spacing: 14) {
            LogoMark()
                .frame(width: 52, height: 52)
                .shadow(color: .black.opacity(scheme == .dark ? 0.4 : 0.12), radius: 5, x: 0, y: 2)
            VStack(alignment: .leading, spacing: 4) {
                Text(Strings.appName)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(palette.ink)
                Text(Strings.tagline)
                    .font(.system(size: 12.5))
                    .foregroundColor(palette.secondary)
            }
        }
        .padding(.bottom, 2)
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(palette.secondary)
                .padding(.leading, 2)
            content()
        }
    }

    // MARK: Shortcut

    private var shortcut: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(action: model.toggleRecording) {
                HStack(spacing: 6) {
                    if model.isRecording {
                        recordingPrompt
                    } else {
                        ForEach(KeyNames.keycaps(for: model.combo), id: \.self) { Keycap(label: $0) }
                    }
                    Spacer(minLength: 12)
                    Text(model.isRecording ? Strings.escToCancel : Strings.clickToChange)
                        .font(.system(size: 12))
                        .foregroundColor(palette.tertiary)
                }
                .padding(.horizontal, 14)
                .frame(height: 58)
            }
            .buttonStyle(CardButtonStyle(isActive: model.isRecording))
            .help(Strings.changeShortcutHelp)

            if let problem = model.problem {
                Notice(symbol: "exclamationmark.circle.fill", text: problem, isStrong: true)
            }
            ForEach(model.warnings, id: \.self) { warning in
                Notice(symbol: "exclamationmark.triangle.fill", text: warning, isStrong: false)
            }
        }
    }

    @ViewBuilder private var recordingPrompt: some View {
        let held = KeyNames.modifierSymbols(model.heldModifiers)
        if held.isEmpty {
            Text(Strings.pressNewShortcut)
                .font(.system(size: 13))
                .foregroundColor(palette.secondary)
        } else {
            ForEach(held, id: \.self) { Keycap(label: $0, isFaded: true) }
        }
    }

    // MARK: Save folder

    private var folder: some View {
        HStack(spacing: 11) {
            Image(systemName: "folder")
                .font(.system(size: 16, weight: .regular))
                .foregroundColor(palette.secondary)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(model.saveDirectory.lastPathComponent)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(palette.ink)
                    .lineLimit(1)
                Text((model.saveDirectory.path as NSString).abbreviatingWithTildeInPath)
                    .font(.system(size: 11.5))
                    .foregroundColor(palette.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 12)
            Button(Strings.changeFolder) { model.chooseFolder(attachedTo: window()) }
                .buttonStyle(QuietButtonStyle())
        }
        .padding(.horizontal, 14)
        .frame(height: 58)
        .modifier(Card())
    }

    // MARK: Login item and permission

    private var options: some View {
        VStack(spacing: 0) {
            loginRow
            Rectangle().fill(palette.hairline).frame(height: 1).padding(.leading, 14)
            permissionRow
        }
        .modifier(Card())
    }

    private var loginRow: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(Strings.launchAtLogin)
                    .font(.system(size: 13))
                    .foregroundColor(palette.ink)
                Spacer()
                Toggle("", isOn: Binding(get: { model.wantsLoginItem }, set: model.setLoginItem))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .tint(palette.accent)
                    .disabled(model.loginItem == .unavailable)
            }
            if model.loginItem == .needsApproval {
                HStack(spacing: 8) {
                    caption(Strings.loginNeedsApproval)
                    Spacer(minLength: 8)
                    Button(Strings.loginOpenSettings, action: model.openLoginItemSettings)
                        .buttonStyle(QuietButtonStyle())
                }
            } else if model.loginItem == .unavailable {
                caption(Strings.loginMoveToApplications)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    private var permissionRow: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text(Strings.screenRecording)
                    .font(.system(size: 13))
                    .foregroundColor(palette.ink)
                Spacer()
                if model.isScreenRecordingGranted {
                    HStack(spacing: 5) {
                        Image(systemName: "checkmark")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(Strings.granted)
                            .font(.system(size: 12.5))
                    }
                    .foregroundColor(palette.secondary)
                } else {
                    Button(Strings.grantAccess, action: model.grantScreenRecording)
                        .buttonStyle(AccentButtonStyle())
                }
            }
            if !model.isScreenRecordingGranted {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    caption(Strings.screenRecordingHint)
                    Spacer(minLength: 8)
                    Button(Strings.reopenApp, action: model.reopenApp)
                        .buttonStyle(QuietButtonStyle())
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11.5))
            .foregroundColor(palette.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Footer

    private var footer: some View {
        HStack {
            Text(Strings.version(Self.versionNumber))
            Spacer()
            Button(action: model.openRepository) {
                HStack(spacing: 3) {
                    Text(Strings.sourceLink)
                    Image(systemName: "arrow.up.right").font(.system(size: 9, weight: .medium))
                }
            }
            .buttonStyle(.plain)
        }
        .font(.system(size: 11.5))
        .foregroundColor(palette.tertiary)
        .padding(.horizontal, 2)
    }

    static var versionNumber: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }
}

private struct ContentHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

// MARK: - Pieces

/// One key, drawn like a keycap.
struct Keycap: View {
    let label: String
    var isFaded = false

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let palette = Palette(scheme)
        let isWide = label.count > 1
        Text(label)
            .font(.system(size: isWide ? 12.5 : 15, weight: .medium, design: .rounded))
            .foregroundColor(palette.ink.opacity(isFaded ? 0.45 : 1))
            .padding(.horizontal, isWide ? 9 : 0)
            .frame(minWidth: 32, minHeight: 32)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(palette.keyFill)
                    .shadow(color: palette.keyShadow, radius: 0, x: 0, y: 1.5)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(palette.keyEdge, lineWidth: 1)
            )
    }
}

/// A line of explanation under the shortcut.
struct Notice: View {
    let symbol: String
    let text: String
    let isStrong: Bool

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let palette = Palette(scheme)
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Image(systemName: symbol)
                .font(.system(size: 11))
                .foregroundColor(palette.accent)
            Text(text)
                .font(.system(size: 12))
                .foregroundColor(isStrong ? palette.ink : palette.secondary)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 3)
    }
}

struct Card: ViewModifier {
    var isActive = false

    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let palette = Palette(scheme)
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(palette.card))
            .overlay(shape.strokeBorder(isActive ? palette.accent : palette.hairline, lineWidth: isActive ? 1.5 : 1))
            .shadow(color: isActive ? palette.accent.opacity(0.22) : .black.opacity(scheme == .dark ? 0 : 0.03),
                    radius: isActive ? 6 : 2, x: 0, y: isActive ? 0 : 1)
    }
}

struct CardButtonStyle: ButtonStyle {
    let isActive: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .modifier(Card(isActive: isActive))
            .opacity(configuration.isPressed ? 0.75 : 1)
            .animation(.easeOut(duration: 0.15), value: isActive)
    }
}

struct QuietButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var scheme

    func makeBody(configuration: Configuration) -> some View {
        let palette = Palette(scheme)
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .foregroundColor(palette.ink)
            .padding(.horizontal, 11)
            .padding(.vertical, 5.5)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(palette.quietFill))
            .opacity(configuration.isPressed ? 0.6 : 1)
            .fixedSize()
    }
}

struct AccentButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var scheme

    func makeBody(configuration: Configuration) -> some View {
        let palette = Palette(scheme)
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .foregroundColor(palette.onAccent)
            .padding(.horizontal, 12)
            .padding(.vertical, 5.5)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(palette.accentFill))
            .opacity(configuration.isPressed ? 0.75 : 1)
            .fixedSize()
    }
}

// MARK: - Logo

/// The app's mark: a paper tile with viewfinder corners and the capture crosshair.
/// The settings header and the app icon are both drawn from this view.
struct LogoMark: View {
    static let ink = Color(hex: 0x262523)
    static let accent = Color(hex: 0xCC785C)

    var body: some View {
        GeometryReader { geometry in
            let side = min(geometry.size.width, geometry.size.height)
            let tile = RoundedRectangle(cornerRadius: side * 0.225, style: .continuous)
            ZStack {
                tile.fill(LinearGradient(colors: [Color(hex: 0xFFFFFF), Color(hex: 0xF0ECE4)],
                                         startPoint: .top, endPoint: .bottom))
                tile.strokeBorder(Color.black.opacity(0.07), lineWidth: max(0.5, side * 0.006))
                ViewfinderCorners()
                    .stroke(Self.ink, style: StrokeStyle(lineWidth: side * 0.062, lineCap: .round, lineJoin: .round))
                    .frame(width: side * 0.54, height: side * 0.54)
                Crosshair()
                    .stroke(Self.accent, style: StrokeStyle(lineWidth: side * 0.062, lineCap: .round))
                    .frame(width: side * 0.2, height: side * 0.2)
            }
            .frame(width: side, height: side)
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
    }
}

struct ViewfinderCorners: Shape {
    func path(in rect: CGRect) -> Path {
        let arm = rect.width * 0.3
        let radius = rect.width * 0.13
        var path = Path()
        // Top left
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + arm))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + radius))
        path.addQuadCurve(to: CGPoint(x: rect.minX + radius, y: rect.minY), control: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX + arm, y: rect.minY))
        // Top right
        path.move(to: CGPoint(x: rect.maxX - arm, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - radius, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + radius), control: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + arm))
        // Bottom right
        path.move(to: CGPoint(x: rect.maxX, y: rect.maxY - arm))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - radius))
        path.addQuadCurve(to: CGPoint(x: rect.maxX - radius, y: rect.maxY), control: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX - arm, y: rect.maxY))
        // Bottom left
        path.move(to: CGPoint(x: rect.minX + arm, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX + radius, y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY - radius), control: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - arm))
        return path
    }
}

struct Crosshair: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return path
    }
}
