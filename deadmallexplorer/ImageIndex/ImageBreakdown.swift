import SwiftUI

nonisolated struct ImageOverview {
    let images: [IndexedPhoto]
    let years: [Int]

    init(_ images: [IndexedPhoto]) {
        self.images = images
        years = Set(images.map(\.photo.year)).sorted()
    }

    func rangeLabel() -> String? {
        guard let first = years.first, let last = years.last else { return nil }
        return first == last ? String(first) : "\(first)–\(last)"
    }

    func siteCount() -> Int { Set(images.map(\.site.id)).count }

    func authorCount() -> Int {
        Set(images.map { $0.photo.author.trimmed().lowercased() }.filter { !$0.isEmpty }).count
    }

    func notedCount(_ marks: ImageLibraryMarks) -> Int {
        images.lazy.filter { marks.annotated.contains($0.id) }.count
    }

    func linkedCount() -> Int { images.lazy.filter { $0.photo.sourceLink() != nil }.count }

    func rightsCount() -> Int { images.lazy.filter { $0.photo.rightsLink() != nil }.count }

    func creditedCount() -> Int {
        images.lazy.filter { !$0.photo.author.trimmed().isEmpty && !$0.photo.license.trimmed().isEmpty }.count
    }

    func eventCount() -> Int {
        images.lazy.filter { !$0.sameYearEvents().isEmpty }.count
    }

    func sizeRange(_ audit: ImageAudit) -> String? {
        guard let headers = audit.headers else { return nil }
        let edges = images.compactMap { headers[$0.id] }.map { max($0.width, $0.height) }
        guard let min = edges.min(), let max = edges.max() else { return nil }
        return min == max ? "\(min) px" : "\(min)–\(max) px"
    }
}

struct ImageGroupBrowser: View {
    let images: [IndexedPhoto]
    let catalog: ImageCatalog
    @Bindable var model: ImageIndexModel
    @State private var ranked = true

    var body: some View {
        let groups = orderedGroups()
        LazyVStack(alignment: .leading, spacing: Datum.gutter) {
            controls(groups.count)
            Text("Open a group to view its images. Percentages use the current results.")
                .font(ArchiveType.detail).foregroundStyle(Ink.muted)
            ForEach(groups) { group in groupCard(group) }
        }
    }

    private func orderedGroups() -> [ImageGroup] {
        let groups = model.group.groups(images, audit: catalog.audit)
        guard ranked else { return groups }
        return groups.sorted { $0.images.count > $1.images.count }
    }

    private func controls(_ total: Int) -> some View {
        HStack {
            Menu {
                Picker("Group by", selection: $model.group) {
                    ForEach(ImageFacet.allCases.filter { $0.available(catalog.audit) }) { facet in
                        Label(facet.rawValue, systemImage: facet.icon()).tag(facet)
                    }
                }
            } label: {
                Label("\(model.group.rawValue) (\(total))", systemImage: "chevron.down")
                    .font(ArchiveType.control).frame(minHeight: Datum.minimumTarget)
            }.accessibilityLabel("Group by \(model.group.rawValue)")
            Spacer()
            Button { ranked.toggle() } label: {
                Label(ranked ? "By count" : "By name", systemImage: "arrow.up.arrow.down")
                    .font(ArchiveType.control).frame(minHeight: Datum.minimumTarget)
            }.accessibilityHint("Switch group order")
        }
    }

    private func groupCard(_ group: ImageGroup) -> some View {
        VStack(alignment: .leading, spacing: Gap.s9) {
            Button { model.showGroup(group.value) } label: {
                VStack(alignment: .leading, spacing: Gap.s9) {
                    groupTitle(group)
                    distribution(group)
                    if !model.selecting { previews(group) }
                }.contentShape(Rectangle())
            }.buttonStyle(LotPress()).accessibilityHint("Show images in this group")
            if model.selecting { selectGroup(group) }
        }.padding(Gap.s14).plate()
    }

    private func groupTitle(_ group: ImageGroup) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Gap.s10) {
            Text(group.value.title).font(ArchiveType.headline).multilineTextAlignment(.leading)
            Spacer()
            Text(String(group.images.count)).foregroundStyle(Ink.orange).font(ArchiveType.numericHeading)
            Image(systemName: "chevron.right").font(ArchiveType.detail).foregroundStyle(Ink.muted)
        }
    }

    private func distribution(_ group: ImageGroup) -> some View {
        let fraction = group.fraction(of: images.count)
        return HStack {
            ProgressView(value: fraction).tint(Ink.orange).accessibilityHidden(true)
            Text(fraction.formatted(.percent.precision(.fractionLength(0...1))))
                .font(Datum.label).foregroundStyle(Ink.muted)
        }
    }

    private func previews(_ group: ImageGroup) -> some View {
        HStack(spacing: Gap.s5) {
            ForEach(group.images.prefix(4)) { item in
                LotImage(file: item.id, pixels: 240).frame(height: 60)
                    .clipShape(.rect(cornerRadius: Corner.r7))
            }
        }.accessibilityHidden(true)
    }

    private func selectGroup(_ group: ImageGroup) -> some View {
        let count = model.selection.selectedCount(in: group.images)
        let complete = count == group.images.count
        return Button { model.toggleRange(group.images) } label: {
            Label(complete ? "Deselect group" : "Select group", systemImage: complete ? "checkmark.circle.fill" : "circle")
                .font(ArchiveType.control).frame(minHeight: Datum.minimumTarget)
        }.accessibilityValue("\(count) of \(group.images.count)")
    }
}

struct ImageCheckBrowser: View {
    let images: [IndexedPhoto]
    let catalog: ImageCatalog
    let model: ImageIndexModel

    var body: some View {
        let summary = ImageOverview(images)
        let flagged = catalog.audit.flagged(in: images)
        VStack(alignment: .leading, spacing: Gap.s16) {
            coverage(summary)
            resolution(summary)
            issueHeading(flagged)
            if flagged.isEmpty { clearResult() }
            else { issues() }
            Label("Checks use local image headers and credit fields. Links are not visited.", systemImage: "info.circle")
                .font(ArchiveType.detail).foregroundStyle(Ink.muted)
        }
    }

    private func coverage(_ summary: ImageOverview) -> some View {
        VStack(alignment: .leading, spacing: Gap.s10) {
            Text("Image records").eyebrow()
            metric("Author and license", summary.creditedCount())
            metric("Web source", summary.linkedCount())
            metric("License link", summary.rightsCount())
            metric("Same year as a site event", summary.eventCount())
            metric("With notes", summary.notedCount(catalog.marks))
        }.padding(Gap.s15).plate()
    }

    private func metric(_ name: String, _ value: Int) -> some View {
        VStack(spacing: Gap.s4) {
            HStack(alignment: .firstTextBaseline) {
                Text(name).font(ArchiveType.secondary)
                Spacer()
                Text("\(value) / \(images.count)").font(Datum.label).foregroundStyle(Ink.muted)
            }
            ProgressView(value: Double(value), total: Double(images.count)).tint(Ink.mint).accessibilityHidden(true)
        }.accessibilityElement(children: .combine)
    }

    @ViewBuilder private func resolution(_ summary: ImageOverview) -> some View {
        if catalog.audit.headers == nil {
            ProgressView("Reading image headers…").frame(maxWidth: .infinity)
        } else if let size = summary.sizeRange(catalog.audit) {
            VStack(alignment: .leading, spacing: Gap.s10) {
                Text("Local files").eyebrow()
                info("Longest edge", size)
                if let storage = catalog.audit.sizeLabel(images) { info("Storage", storage) }
            }.padding(Gap.s15).plate()
        }
    }

    private func info(_ name: String, _ value: String) -> some View {
        HStack {
            Text(name).font(ArchiveType.secondary)
            Spacer()
            Text(value).font(Datum.label).foregroundStyle(Ink.muted)
        }.accessibilityElement(children: .combine)
    }

    private func issueHeading(_ flagged: [IndexedPhoto]) -> some View {
        VStack(alignment: .leading, spacing: Gap.s6) {
            LotSection(title: "Images to review", count: flagged.count)
            if !flagged.isEmpty {
                Text("An image can appear in more than one check. Open a check to see its images.")
                    .font(ArchiveType.detail).foregroundStyle(Ink.muted)
                if model.selecting {
                    Button("Select all for review") { model.selection.include(flagged) }
                        .buttonStyle(.bordered)
                }
            }
        }
    }

    @ViewBuilder private func clearResult() -> some View {
        if catalog.audit.headers != nil {
            Label("No findings in these records", systemImage: "checkmark.circle").foregroundStyle(Ink.mint)
        }
    }

    private func issues() -> some View {
        VStack(spacing: Gap.s10) {
            ForEach(ImageFinding.allCases) { issue in
                let matches = catalog.audit.matching(issue, in: images)
                if !matches.isEmpty { check(issue, matches.count) }
            }
        }
    }

    private func check(_ issue: ImageFinding, _ count: Int) -> some View {
        Button { model.showFinding(issue) } label: {
            GuideLine(icon: issue.icon(), title: "\(issue.rawValue) · \(count)", detail: issue.explanation(), tint: Ink.sun)
        }.buttonStyle(LotPress()).plate()
    }
}
