import SwiftUI

struct ComparisonMatch: Identifiable {
    let a: LensMoment
    let b: LensMoment
    let firstMark: Int
    let secondMark: Int
    var id: String { "\(a.index)/\(b.index)" }

    func offset() -> Int { abs(firstMark - secondMark) }

    func caption(_ pair: PairAnalysis) -> String {
        if firstMark == secondMark { return "Aligned" }
        return "\(firstMark < secondMark ? "A" : "B") · \(pair.years(offset())) earlier"
    }

    func text(_ pair: PairAnalysis, axis: ComparisonAxis) -> String {
        [caption(pair), axis.caption(firstMark), a.excerpt(), axis.caption(secondMark), b.excerpt()]
            .joined(separator: "\n")
    }

    func precedes(_ other: ComparisonMatch) -> Bool {
        if offset() != other.offset() { return offset() < other.offset() }
        if firstMark != other.firstMark { return firstMark < other.firstMark }
        if secondMark != other.secondMark { return secondMark < other.secondMark }
        if a.index != other.a.index { return a.index < other.a.index }
        return b.index < other.b.index
    }
}

struct ComparisonMatchQuery {
    var tolerance = 3
    var includeExact = true

    func candidates(pair: PairAnalysis, axis: ComparisonAxis) -> [ComparisonMatch] {
        let first = LensMoment.indexed(pair.a), second = LensMoment.indexed(pair.b)
        return first.flatMap { a in
            second.compactMap { b in match(a, b, axis: axis) }
        }.sorted { $0.precedes($1) }
    }

    private func match(_ a: LensMoment, _ b: LensMoment, axis: ComparisonAxis) -> ComparisonMatch? {
        let first = axis.mark(a.event.year, for: a.site)
        let second = axis.mark(b.event.year, for: b.site)
        guard abs(first - second) <= tolerance, includeExact || first != second else { return nil }
        return ComparisonMatch(a: a, b: b, firstMark: first, secondMark: second)
    }

    func report(pair: PairAnalysis, axis: ComparisonAxis, matches: [ComparisonMatch]) -> String {
        let scope = includeExact ? "Including exact matches." : "Excluding exact matches."
        let intro = [pair.name(), axis.explanation(), "Within \(pair.years(tolerance)). \(scope)"]
        return (intro + matches.map { $0.text(pair, axis: axis) }).joined(separator: "\n\n")
    }
}

/// A near match is an invitation to compare two events, never an assertion
/// that they describe the same process or that one caused the other.
struct ComparisonMatches: View {
    let pair: PairAnalysis
    let axis: ComparisonAxis
    let inspect: (Int) -> Void
    @State private var query = ComparisonMatchQuery()

    var body: some View {
        let matches = query.candidates(pair: pair, axis: axis)
        LazyVStack(alignment: .leading, spacing: Gap.s15) {
            options()
            summary(matches)
            if matches.isEmpty { empty() }
            ForEach(matches) { match in matchCard(match) }
        }
    }

    private func options() -> some View {
        VStack(alignment: .leading, spacing: Gap.s10) {
            Stepper("Within \(pair.years(query.tolerance))", value: $query.tolerance, in: 1...25)
            Toggle("Include exact matches", isOn: $query.includeExact)
            Text("Each event at A is paired with all events at B within this interval. Closest pairs appear first.")
                .font(ArchiveType.detail).foregroundStyle(Ink.muted)
        }.font(ArchiveType.secondary)
    }

    private func summary(_ matches: [ComparisonMatch]) -> some View {
        HStack {
            LotSection(title: "Event pairs", count: matches.count)
            if !matches.isEmpty {
                ShareLink(item: query.report(pair: pair, axis: axis, matches: matches))
                    .accessibilityLabel("Share event pairs")
            }
        }
    }

    private func empty() -> some View {
        LotHint(icon: "calendar", headline: "No events this close",
                detail: "Increase the interval or try aligning the sites by opening or closing year.")
    }

    private func matchCard(_ match: ComparisonMatch) -> some View {
        VStack(alignment: .leading, spacing: Gap.s10) {
            Text(match.caption(pair)).font(ArchiveType.headline).foregroundStyle(Ink.orange)
            eventLink(match.a, mark: match.firstMark)
            Divider()
            eventLink(match.b, mark: match.secondMark)
            details(match)
        }.padding(Gap.s15).plate()
    }

    private func eventLink(_ moment: LensMoment, mark: Int) -> some View {
        Button { inspect(mark) } label: {
            HStack(spacing: Gap.s9) {
                pair.side(of: moment.site).marker()
                VStack(alignment: .leading, spacing: Gap.s4) {
                    Text(moment.event.summary()).font(ArchiveType.control)
                    Text(axis.caption(mark)).font(ArchiveType.detail).foregroundStyle(Ink.muted)
                }
                Spacer()
                Image(systemName: "scope").foregroundStyle(Ink.orange)
            }.frame(minHeight: Datum.minimumTarget).multilineTextAlignment(.leading)
        }.buttonStyle(LotPress()).accessibilityHint("Show both sites at this position")
    }

    private func details(_ match: ComparisonMatch) -> some View {
        DisclosureGroup("Read both events") {
            ForEach([match.a, match.b]) { moment in
                VStack(alignment: .leading, spacing: Gap.s6) {
                    Text(pair.title(for: moment.site)).font(ArchiveType.detailBold)
                    Text(moment.event.detail).font(ArchiveType.secondary).foregroundStyle(Ink.muted)
                }.frame(maxWidth: .infinity, alignment: .leading).padding(.top, Gap.s10)
            }
        }.font(ArchiveType.control)
    }
}
