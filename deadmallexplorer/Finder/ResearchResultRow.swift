import SwiftUI

struct ResearchResultRow: View {
    @Environment(LotCoordinator.self) private var navigator
    @Environment(LotNotebook.self) private var book
    @Environment(LotArchive.self) private var archive
    @State private var expanded = false
    let record: ResearchRecord
    let terms: ResearchTerms

    var body: some View {
        VStack(alignment: .leading, spacing: Gap.s10) {
            Button(action: expand) { summary() }
                .buttonStyle(LotPress()).accessibilityHint(expanded ? "Collapse details" : "Show details")
            if expanded { details() }
            Divider()
            HStack {
                destination()
                Spacer()
                secondaryActions()
            }.font(ArchiveType.control).frame(minHeight: Datum.minimumTarget)
        }.padding(.horizontal, Gap.s14).padding(.top, Gap.s14).padding(.bottom, Gap.s4).plate()
    }

    private func summary() -> some View {
        VStack(alignment: .leading, spacing: Gap.s10) {
            Label(record.category.rawValue, systemImage: record.category.symbol()).eyebrow(tint: Ink.blue)
            HStack(spacing: Datum.gutter) {
                if let file = record.picture {
                    LotImage(file: file, pixels: 240).frame(width: 60, height: 60).clipShape(.rect(cornerRadius: Corner.r9))
                }
                VStack(alignment: .leading, spacing: Gap.s5) {
                    Text(record.title).font(ArchiveType.headline)
                    Text(record.subtitle).font(ArchiveType.detail).foregroundStyle(Ink.muted)
                }.frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: expanded ? "chevron.up" : "chevron.down").font(ArchiveType.caption)
            }
            if !expanded && !record.detail.isEmpty {
                Text(terms.excerpt(record.detail)).font(ArchiveType.secondary).lineLimit(3).foregroundStyle(Ink.muted)
            }
        }.multilineTextAlignment(.leading).contentShape(Rectangle())
    }

    @ViewBuilder private func details() -> some View {
        if !record.detail.isEmpty {
            Text(record.detail).font(ArchiveType.secondary).lineSpacing(Gap.s4).textSelection(.enabled)
        }
        if case .event(let id, let index) = record.target, let site = archive.site(id), site.events.indices.contains(index) {
            Button("Add to timeline") { navigator.build(site, event: site.events[index]) }
                .font(ArchiveType.control).frame(minHeight: Datum.minimumTarget)
        }
        ShareLink(item: record.readingCopy()) {
            Label("Share record", systemImage: "square.and.arrow.up").font(ArchiveType.control)
                .frame(minHeight: Datum.minimumTarget)
        }
    }

    @ViewBuilder private func destination() -> some View {
        if case .source(_, let url) = record.target {
            ArchiveLink(destination: url) { Label(record.target.action(), systemImage: "arrow.up.right") }
        } else {
            Button(record.target.action(), action: open).accessibilityHint(record.title)
        }
    }

    @ViewBuilder private func secondaryActions() -> some View {
        if record.siteIDs.count == 1, let id = record.siteIDs.first, let site = archive.site(id) {
            LotBookmark(site: site, overlay: false)
            Menu {
                Button("Open site", systemImage: site.siteIcon()) { navigator.open(site) }
                SiteActions(site: site)
            } label: {
                Image(systemName: "ellipsis").frame(width: Datum.minimumTarget, height: Datum.minimumTarget)
            }.accessibilityLabel("Site options for \(site.name)")
        }
    }

    private func open() {
        switch record.target {
        case .site(let id), .event(let id, _):
            if let site = archive.site(id) { navigator.open(site) }
        case let .frame(siteID, layer, file):
            if let site = archive.site(siteID), let photo = site.withDrawings().first(where: { $0.file == file }) {
                navigator.view(site, layer, photo)
            }
        case .note(let id):
            if let note = book.notes.first(where: { $0.id == id }), let site = archive.site(note.siteID) {
                navigator.annotate(site, note: note)
            }
        case .folder(let id): navigator.go(.collection(id))
        case .volume(let id), .entry(let id, _): navigator.openTimeline(id)
        case .source: break // ArchiveLink handles external access and offline fallback.
        }
    }

    private func expand() { expanded.toggle() }
}

struct ResearchReadingList: View {
    @Environment(\.dismiss) private var dismiss
    let results: ResearchResults

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Gap.s14) {
                    notice()
                    ForEach(results.hits) { hit in
                        Text(hit.record.readingCopy()).textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Divider()
                    }
                }.insets().padding(.vertical, Gap.s14)
            }.lotSurface().navigationTitle("Review results")
                .toolbar { Button("Done") { dismiss() } }
                .safeAreaInset(edge: .bottom) { shareButton() }
        }
    }

    private func notice() -> some View {
        let privateCount = results.hits.filter { $0.record.personal }.count
        return VStack(alignment: .leading, spacing: Gap.s8) {
            LotSection(title: "Reading list", count: results.hits.count)
            Text("This text includes the full records below. Images are described in words.")
                .font(ArchiveType.secondary).foregroundStyle(Ink.muted)
            if privateCount > 0 {
                Label("Includes personal records (\(privateCount))", systemImage: "lock").foregroundStyle(Ink.sun)
            }
        }.padding(Gap.s15).plate()
    }

    private func shareButton() -> some View {
        ShareLink(item: results.export()) {
            Label("Share text", systemImage: "square.and.arrow.up")
        }.buttonStyle(LotPrimaryStyle()).insets().padding(.vertical, Gap.s9).background(Ink.night)
    }
}
