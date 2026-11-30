import AppKit
import SwiftUI

public struct PopoverView: View {
    @ObservedObject var model: AppModel

    public init(model: AppModel) { self.model = model }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            muteAllCard
            CappedHeight(maxHeight: 440) {
                ScrollView { list }.scrollBounceBehavior(.basedOnSize)
            }
            if model.needsPermissionHint { permissionHint }
            if let error = model.lastError { errorNote(error) }
        }
        .padding(14)
        .frame(width: 340)
        .background(WindowFitter())
        .environment(\.layoutDirection, model.strings.language.isRightToLeft ? .rightToLeft : .leftToRight)
        .onAppear { model.refresh() }
    }

    // MARK: - Header

    private var header: some View {
        HStack {
            Text(model.strings.text(.title))
                .font(.title3.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            Spacer()
            settingsMenu
        }
        .padding(.leading, 4)
    }

    private var settingsMenu: some View {
        Menu {
            Picker(selection: $model.languageChoice) {
                Text(model.strings.text(.systemLanguage)).tag(String?.none)
                Divider()
                ForEach(AppLanguage.allCases) { language in
                    Text(language.nativeName).tag(String?.some(language.rawValue))
                }
            } label: {
                Label(model.strings.text(.language), systemImage: "globe")
            }
            .pickerStyle(.menu)
            Toggle(isOn: $model.launchAtLogin) {
                Label(model.strings.text(.launchAtLogin), systemImage: "power")
            }
            Divider()
            Button(model.strings.text(.quit)) { NSApplication.shared.terminate(nil) }
                .keyboardShortcut("q")
        } label: {
            Image(systemName: "ellipsis")
        }
        .menuStyle(.button)
        .buttonStyle(CircleButtonStyle())
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel(model.strings.text(.settings))
    }

    private var muteAllCard: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                CircleGlyph(systemName: model.muteAll ? "speaker.slash.fill" : "speaker.wave.2.fill",
                            isOn: model.muteAll, diameter: 30)
                    .accessibilityHidden(true)
                Text(model.strings.text(.muteAll)).fontWeight(.medium)
                Spacer()
                Toggle(model.strings.text(.muteAll), isOn: Binding(get: { model.muteAll }, set: { model.muteAll = $0 }))
                    .toggleStyle(.switch)
                    .labelsHidden()
                    .tint(.red)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
            .onTapGesture { model.muteAll.toggle() }
            if let volume = model.systemVolume {
                Divider().padding(.leading, 52)
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(model.strings.text(.systemVolume)).fontWeight(.medium)
                        Spacer()
                        Text(model.strings.percent(volume))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: Binding(get: { volume }, set: { model.setSystemVolume($0) }), in: 0...1)
                        .controlSize(.small)
                        .accessibilityLabel(model.strings.text(.systemVolume))
                }
                .padding(.leading, 52)
                .padding(.trailing, 12)
                .padding(.vertical, 9)
                .opacity(model.muteAll ? 0.4 : 1)
            }
        }
        .card()
    }

    // MARK: - App list

    @ViewBuilder
    private var list: some View {
        let sections = model.sections
        let strings = model.strings
        VStack(alignment: .leading, spacing: 12) {
            if sections.playing.isEmpty && sections.recent.isEmpty && sections.adjusted.isEmpty {
                emptyState
            }
            section(strings.text(.sectionPlaying), rows: sections.playing)
            section(strings.text(.sectionRecent), rows: sections.recent)
            section(strings.text(.sectionAdjusted), rows: sections.adjusted)
        }
    }

    @ViewBuilder
    private func section(_ title: String, rows: [AppRow]) -> some View {
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.leading, 4)
                    .accessibilityAddTraits(.isHeader)
                VStack(spacing: 0) {
                    ForEach(rows) { row in
                        if row.id != rows.first?.id { Divider().padding(.leading, 56) }
                        AppRowView(row: row, model: model)
                    }
                }
                .card()
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "speaker.zzz.fill")
                .font(.system(size: 28))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(.secondary)
            Text(model.strings.text(.emptyState))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 22)
        .padding(.horizontal, 12)
        .card()
    }

    // MARK: - Notes

    private var permissionHint: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .symbolRenderingMode(.multicolor)
                .font(.title3)
            VStack(alignment: .leading, spacing: 6) {
                Text(model.strings.text(.permissionHint))
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
                Button(model.strings.text(.openSettings)) {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AudioCapture") {
                        NSWorkspace.shared.open(url)
                    }
                }
                .controlSize(.small)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .card()
    }

    private func errorNote(_ message: String) -> some View {
        Label(message, systemImage: "xmark.octagon.fill")
            .font(.caption)
            .foregroundStyle(.red)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 4)
    }
}

struct AppRowView: View {
    let row: AppRow
    @ObservedObject var model: AppModel

    var body: some View {
        HStack(spacing: 10) {
            AppIcon(row: row)
            VStack(alignment: .leading, spacing: 2) {
                titleLine
                Slider(value: Binding(get: { row.setting.volume },
                                      set: { model.setVolume($0, for: row.id) }), in: 0...1)
                    .controlSize(.small)
                    .opacity(row.setting.muted ? 0.4 : 1)
                    .accessibilityLabel(row.name)
            }
            muteButton
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
    }

    private var titleLine: some View {
        HStack(spacing: 5) {
            Text(row.name)
                .fontWeight(.medium)
                .lineLimit(1)
                .layoutPriority(1)
            if row.isPlaying {
                // Deliberately static: a continuous symbolEffect costs 15–25% CPU while the window is open.
                Image(systemName: "waveform")
                    .font(.caption)
                    .foregroundStyle(.tint)
                    .opacity(row.setting.muted ? 0.4 : 1)
                    .accessibilityHidden(true)
            }
            if let stoppedAt = row.stoppedAt {
                Text(model.strings.timeAgo(from: stoppedAt, now: Date()))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            Text(model.strings.percent(row.setting.volume))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .opacity(row.setting.muted ? 0.5 : 1)
                .fixedSize()
        }
    }

    private var muteButton: some View {
        Button {
            model.toggleMute(for: row.id)
        } label: {
            if row.setting.muted {
                Image(systemName: "speaker.slash.fill")
            } else {
                Image(systemName: "speaker.wave.3.fill", variableValue: row.setting.volume)
            }
        }
        .buttonStyle(CircleButtonStyle(isOn: row.setting.muted))
        .help(model.strings.text(row.setting.muted ? .unmute : .mute))
        .accessibilityLabel(model.strings.text(row.setting.muted ? .unmute : .mute))
    }
}

/// The app's own icon, or a system-style colored tile for processes without a bundle.
private struct AppIcon: View {
    let row: AppRow
    private let size: CGFloat = 34

    var body: some View {
        Group {
            if let path = row.bundleURL?.path {
                Image(nsImage: NSWorkspace.shared.icon(forFile: path)).resizable()
            } else {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill((isSystemSounds ? Color.pink : Color.gray).gradient)
                    .overlay {
                        Image(systemName: isSystemSounds ? "bell.fill" : "terminal.fill")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(.white)
                    }
                    .padding(3)   // matches the transparent margin of real icons
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private var isSystemSounds: Bool { row.id == AppModel.systemSoundsKey }
}

// MARK: - Shared parts

/// `frame` resized to `height` with its top edge kept in place.
func frameFitting(_ frame: NSRect, height: CGFloat) -> NSRect {
    NSRect(x: frame.minX, y: frame.maxY - height, width: frame.width, height: height)
}

/// Shrinks the window to its content, keeping the top edge at the menu bar. A `MenuBarExtra` window grows with its
/// content but never shrinks, which leaves shorter content floating in the middle of the old, taller window.
private struct WindowFitter: NSViewRepresentable {
    final class FitView: NSView {
        override func setFrameSize(_ newSize: NSSize) {
            super.setFrameSize(newSize)
            fit()
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            fit()
        }

        private func fit() {
            // After the current layout pass: resizing the window inside it would re-enter layout.
            DispatchQueue.main.async { [weak self] in
                guard let self, let window = self.window, self.bounds.height > 0 else { return }
                let chrome = window.frame.height - window.contentLayoutRect.height
                let fitted = frameFitting(window.frame, height: self.bounds.height + chrome)
                if abs(fitted.height - window.frame.height) > 0.5 { window.setFrame(fitted, display: true) }
            }
        }
    }

    func makeNSView(context: Context) -> FitView { FitView() }
    func updateNSView(_ view: FitView, context: Context) {}
}

/// The content's ideal height, at most `maxHeight`. Deliberately ignores the proposed height: the menu bar window
/// opens at the minimum size, where a flexible scroll area would collapse to zero.
struct CappedHeight: Layout {
    let maxHeight: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let content = subviews.first else { return .zero }
        let ideal = content.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        return CGSize(width: ideal.width, height: min(ideal.height, maxHeight))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}

/// Round Control Center style button face: neutral when off, colored when on.
private struct CircleGlyph: View {
    let systemName: String
    let isOn: Bool
    let diameter: CGFloat

    var body: some View {
        Image(systemName: systemName)
            .contentTransition(.symbolEffect(.replace))
            .modifier(CircleFace(isOn: isOn, diameter: diameter, highlighted: false))
    }
}

private struct CircleFace: ViewModifier {
    let isOn: Bool
    let diameter: CGFloat
    let highlighted: Bool
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        content
            .font(.system(size: diameter * 0.43, weight: .semibold))
            .foregroundStyle(isOn ? Color.white : Color.primary)
            .frame(width: diameter, height: diameter)
            .background(Circle().fill(isOn ? Color.red : Color.primary.opacity(highlighted ? 0.18 : 0.1)))
            .overlay {
                if contrast == .increased && !isOn { Circle().strokeBorder(Color.primary.opacity(0.3)) }
            }
    }
}

private struct CircleButtonStyle: ButtonStyle {
    var isOn = false

    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration, isOn: isOn) }

    private struct Face: View {
        let configuration: Configuration
        let isOn: Bool
        @State private var hovering = false

        var body: some View {
            configuration.label
                .modifier(CircleFace(isOn: isOn, diameter: 28, highlighted: hovering))
                .contentShape(Circle())
                .scaleEffect(configuration.isPressed ? 0.92 : 1)
                .animation(.snappy(duration: 0.15), value: configuration.isPressed)
                .onHover { hovering = $0 }
        }
    }
}

private struct CardModifier: ViewModifier {
    @Environment(\.colorSchemeContrast) private var contrast
    private let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)

    func body(content: Content) -> some View {
        content
            .background(shape.fill(Color.primary.opacity(0.06)))
            .overlay {
                if contrast == .increased { shape.strokeBorder(Color.primary.opacity(0.2)) }
            }
    }
}

private extension View {
    func card() -> some View { modifier(CardModifier()) }
}
