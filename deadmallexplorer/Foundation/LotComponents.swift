import SwiftUI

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
            label.font(.headline).frame(maxWidth: .infinity, minHeight: 52)
                .foregroundStyle(Ink.night)
                .background(Ink.orange, in: .rect(cornerRadius: 15))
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
        font(Datum.label).tracking(1.05).textCase(.uppercase).foregroundStyle(tint)
    }

    func compactBadge(tint: Color = Ink.orange) -> some View {
        font(Datum.micro).tracking(0.6).textCase(.uppercase)
            .foregroundStyle(tint).padding(.horizontal, 9).padding(.vertical, 6)
            .background(tint.opacity(0.13), in: .rect(cornerRadius: 7))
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
            Image(systemName: icon).font(.system(size: 18, weight: .semibold))
                .foregroundStyle(active ? Ink.orange : Ink.text)
                .frame(width: 44, height: 44)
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
        HStack(spacing: 6) {
            if let icon { Image(systemName: icon).font(.subheadline) }
            Text(title).font(.subheadline.weight(.semibold))
        }.lineLimit(1).fixedSize().padding(.horizontal, 15).frame(minHeight: 37)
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
        HStack(spacing: 9) {
            Text(title).font(Datum.heading).tracking(-0.45)
            if let count {
                Text(String(count)).font(Datum.label).foregroundStyle(Ink.muted)
                    .padding(.horizontal, 7).padding(.vertical, 4).background(Ink.raised, in: Capsule())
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
        VStack(spacing: 12) {
            Image(systemName: icon).font(.largeTitle).foregroundStyle(Ink.orange)
            Text(headline).font(.title3.bold())
            Text(detail).font(.subheadline).foregroundStyle(Ink.muted).lineSpacing(3)
        }.multilineTextAlignment(.center).padding(24).frame(maxWidth: .infinity)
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
        }.padding(.horizontal, 14).frame(minHeight: 48).plate(radius: 14)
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
        HStack(spacing: 14) {
            Image(systemName: icon).font(.headline).frame(width: 26).foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.body.weight(.medium)).foregroundStyle(Ink.text)
                if let detail { Text(detail).font(.footnote).foregroundStyle(Ink.muted) }
            }
            Spacer(minLength: 4)
            if !symbol.isEmpty {
                Image(systemName: symbol).font(.footnote.weight(.semibold)).foregroundStyle(Ink.muted)
            }
        }.multilineTextAlignment(.leading).padding(16).contentShape(Rectangle())
    }
}
