import SwiftUI

/// Keep the action inside the editor's safe area throughout keyboard transitions.
struct EditorKeyboardAction: View {
    @State private var visible = false

    var body: some View {
        VStack(spacing: 0) {
            if visible {
                Button {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                } label: {
                    Text("Done").font(ArchiveType.headline)
                        .frame(maxWidth: .infinity, minHeight: Datum.minimumTarget, alignment: .trailing)
                        .padding(.horizontal, Datum.inset)
                        .contentShape(Rectangle())
                }
                .background(Ink.panel)
                .accessibilityIdentifier("editor.dismissKeyboard")
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in visible = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in visible = false }
    }
}

struct LotBackdrop: View {
    var body: some View {
        ZStack {
            Ink.night
            RadialGradient(colors: [Ink.blue.opacity(0.10), Ink.clear], center: .topTrailing, startRadius: 12, endRadius: 510)
            SurveyGrid(step: 33)
                .foregroundStyle(Ink.muted.opacity(0.065))
                .mask(LinearGradient(colors: [Ink.text, Ink.text.opacity(0.32), Ink.text.opacity(0.65)], startPoint: .top, endPoint: .bottom))
        }.ignoresSafeArea().allowsHitTesting(false)
    }
}

struct SurveyGrid: View {
    var step: CGFloat
    var body: some View {
        Canvas { context, size in
            var lines = Path()
            for x in stride(from: 0, to: size.width, by: step) {
                lines.move(to: CGPoint(x: x, y: 0))
                lines.addLine(to: CGPoint(x: x, y: size.height))
            }
            for y in stride(from: 0, to: size.height, by: step) {
                lines.move(to: CGPoint(x: 0, y: y))
                lines.addLine(to: CGPoint(x: size.width, y: y))
            }
            context.stroke(lines, with: .foreground, lineWidth: 0.6)
        }.accessibilityHidden(true)
    }
}

struct LotPrimaryStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        PrimaryFace(label: configuration.label, pressed: configuration.isPressed)
    }

    private struct PrimaryFace: View {
        @Environment(\.isEnabled) private var enabled
        let label: ButtonStyleConfiguration.Label
        let pressed: Bool
        var body: some View {
            label.font(ArchiveType.headline).frame(maxWidth: .infinity, minHeight: Datum.buttonHeight)
                .foregroundStyle(Ink.night)
                .background(Ink.orange, in: .rect(cornerRadius: Datum.primaryRadius))
                .opacity(!enabled ? 0.42 : pressed ? 0.78 : 1)
        }
    }
}

struct LotPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.7 : 1)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
    }
}

extension View {
    func plate(_ fill: Color = Ink.panel, radius: CGFloat = Datum.radius) -> some View {
        background(fill, in: .rect(cornerRadius: radius))
            .overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(Ink.text.opacity(0.07)))
    }

    func lotSurface() -> some View {
        background { LotBackdrop() }.foregroundStyle(Ink.text)
            .toolbarBackground(Ink.night, for: .navigationBar)
            .navigationBarTitleDisplayMode(.inline)
    }

    func eyebrow(tint: Color = Ink.muted) -> some View {
        font(Datum.label).tracking(LetterSpacing.eyebrow).textCase(.uppercase).foregroundStyle(tint)
    }

    func compactBadge(tint: Color = Ink.orange) -> some View {
        font(Datum.micro).tracking(LetterSpacing.badge).textCase(.uppercase)
            .foregroundStyle(tint).padding(.horizontal, Gap.s9).padding(.vertical, Gap.s6)
            .background(tint.opacity(0.13), in: .rect(cornerRadius: Corner.r7))
    }

    func insets() -> some View {
        padding(.horizontal, Datum.inset)
    }
}

struct RoundKey: View {
    let title: String
    let icon: String
    var active = false
    var overlay = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: icon).font(ArchiveType.filterIcon)
                .foregroundStyle(active ? Ink.orange : Ink.text)
                .frame(width: Datum.minimumTarget, height: Datum.minimumTarget)
                .background(overlay ? Ink.shade.opacity(0.68) : Ink.raised.opacity(0.68), in: Circle())
                .overlay(Circle().strokeBorder(Ink.text.opacity(0.09)))
        }.buttonStyle(LotPress()).accessibilityLabel(title)
    }
}

struct LotChip: View {
    let title: String
    var icon: String?
    var selected: Bool
    var body: some View {
        HStack(spacing: Gap.s6) {
            if let icon { Image(systemName: icon).font(ArchiveType.secondary) }
            Text(title).font(ArchiveType.control)
        }.lineLimit(1).fixedSize().padding(.horizontal, Gap.s15).frame(minHeight: Datum.minimumTarget)
            .foregroundStyle(selected ? Ink.night : Ink.text)
            .background(selected ? Ink.orange : Ink.panel, in: Capsule())
            .overlay(Capsule().strokeBorder(selected ? Ink.clear : Ink.rule.opacity(0.65)))
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct LotSection: View {
    let title: String
    var count: Int?
    var body: some View {
        HStack(spacing: Gap.s9) {
            Text(title).font(Datum.heading).tracking(LetterSpacing.section)
            if let count {
                Text(String(count)).font(Datum.label).foregroundStyle(Ink.muted)
                    .padding(.horizontal, Gap.s7).padding(.vertical, Gap.s4).background(Ink.raised, in: Capsule())
            }
            Spacer(minLength: 0)
        }
    }
}

struct LotHint: View {
    let icon: String
    let headline: String
    let detail: String
    var body: some View {
        VStack(spacing: Datum.gutter) {
            Image(systemName: icon).font(ArchiveType.display).foregroundStyle(Ink.orange)
            Text(headline).font(ArchiveType.panelTitle)
            Text(detail).font(ArchiveType.secondary).foregroundStyle(Ink.muted).lineSpacing(Gap.s3)
        }.multilineTextAlignment(.center).padding(Gap.s24).frame(maxWidth: .infinity)
    }
}

struct LotSearch: View {
    @Binding var query: String
    let hint: String
    @FocusState private var focused: Bool
    var focus = false
    var body: some View {
        HStack {
            Image(systemName: "magnifyingglass").foregroundStyle(Ink.muted)
            TextField(hint, text: $query).focused($focused)
                .autocorrectionDisabled().submitLabel(.search)
            if !query.isEmpty {
                Button(action: clearQuery) {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Ink.muted)
                }.accessibilityLabel("Clear search")
            }
        }.padding(.horizontal, Gap.s14).frame(minHeight: Datum.searchHeight).plate(radius: Corner.r14)
            .onAppear { focused = focus }
    }

    private func clearQuery() { query = "" }
}

struct GuideLine: View {
    let icon: String
    let title: String
    var detail: String?
    var symbol = "chevron.right"
    var tint = Ink.orange
    var body: some View {
        HStack(spacing: Gap.s14) {
            Image(systemName: icon).font(ArchiveType.headline).frame(width: 26).foregroundStyle(tint)
            VStack(alignment: .leading, spacing: Gap.s4) {
                Text(title).font(ArchiveType.primaryMedium).foregroundStyle(Ink.text)
                if let detail { Text(detail).font(ArchiveType.detail).foregroundStyle(Ink.muted) }
            }
            Spacer(minLength: Gap.s4)
            if !symbol.isEmpty {
                Image(systemName: symbol).font(ArchiveType.detailStrong).foregroundStyle(Ink.muted)
            }
        }.multilineTextAlignment(.leading).padding(Gap.s16).contentShape(Rectangle())
    }
}
