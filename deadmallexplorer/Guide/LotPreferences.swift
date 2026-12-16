import SwiftUI
import StoreKit

enum GuidePage: Hashable {
    case about, privacy, storage, credits, help, lens, export
    @ViewBuilder func screen() -> some View {
        switch self {
        case .about: AfterlotAbout()
        case .privacy: LotPrivacy()
        case .storage: LocalRecords()
        case .credits: ArchiveBibliography()
        case .help: FieldManual()
        case .lens: TimeLens()
        case .export: ResearchExport()
        }
    }
}

enum GuideAddress {
    static let home = URL(string: "https://www.termsfeed.com/live/3b0cc9c8-96d5-4da3-b8b4-f9668bf37e9b")!
    static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
}

struct LotPreferences: View {
    @Environment(LotCoordinator.self) private var navigator
    @Environment(LotNotebook.self) private var book
    @Environment(LotArchive.self) private var archive
    @Environment(\.requestReview) private var requestReview
    @Environment(\.externalAccess) private var access
    @Environment(ChronicleLedger.self) private var ledger
    @State private var ratingOffline = false
    @State private var reviewNotice = false
    @State private var sampleLoaded = false
    @AppStorage("lot.grid") private var grid = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text("Settings").font(Datum.title).tracking(-0.9)
                identity()
                preferences()
                localData()
                support()
                legal()
                Text("Afterlot   /   \(GuideAddress.version)").eyebrow().frame(maxWidth: .infinity)
            }.insets().padding(.top, 12).padding(.bottom, 28)
        }.lotSurface().toolbar(.hidden, for: .navigationBar)
            .overlay(alignment: .bottom, content: ratingNotice)
            .alert("Rating requires a connection", isPresented: $ratingOffline) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("You can rate Afterlot in the App Store when you’re back online.")
            }
            .alert("Sample data loaded", isPresented: $sampleLoaded) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Bookmarks, notes, local sites, a collection and a demo timeline are ready.")
            }
    }

    @ViewBuilder private func ratingNotice() -> some View {
        if reviewNotice {
            Text("Rating requests are managed by iOS.").font(.footnote.weight(.medium))
                .padding(14).plate(Ink.raised).padding(.bottom, 12).allowsHitTesting(false)
        }
    }

    private func identity() -> some View {
        Button(action: about) {
            HStack(spacing: 16) {
                AfterlotMark(framed: true).frame(width: 76).clipShape(.rect(cornerRadius: 16))
                archiveSummary()
                Spacer()
                Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(Ink.muted)
            }.padding(14).plate()
        }.buttonStyle(LotPress())
    }
    private func archiveSummary() -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("About Afterlot").font(.headline)
            Text("\(archive.sites.count) sites · \(archive.photoCount()) images")
                .font(.subheadline).foregroundStyle(Ink.muted)
        }
    }
    private func preferences() -> some View {
        group("Browsing") {
            Toggle("Grid layout", isOn: $grid).padding(16)
            Divider()
            historyToggle()
        }
    }
    private func historyToggle() -> some View {
        Toggle(isOn: Binding(get: { book.keepsHistory }, set: book.setHistory)) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Recently viewed sites")
                Text("Turning this off clears recent sites.").font(.footnote).foregroundStyle(Ink.muted)
            }
        }.padding(16)
    }
    private func localData() -> some View {
        group("Archive") {
            line("internaldrive", "On-device data", .storage)
            Divider()
            line("books.vertical", "Sources & credits", .credits)
        }
    }
    private func testing() -> some View {
        group("Testing") {
            Button(action: loadSample) {
                GuideLine(
                    icon: "tray.and.arrow.down",
                    title: "Load sample data",
                    detail: "Local sites, bookmarks, notes, collection and timeline",
                    symbol: ""
                )
            }
        }
    }
    private func loadSample() {
        LotSampleData.load(archive: archive, book: book, ledger: ledger)
        sampleLoaded = true
    }
    private func support() -> some View {
        group("Using Afterlot") {
            Button(action: navigator.tour) { GuideLine(icon: "rectangle.stack", title: "Replay tour") }
            Divider()
            line("questionmark.circle", "Field guide", .help)
            Divider()
            ratingButton()
        }
    }
    private func ratingButton() -> some View {
        Button(action: rate) {
            GuideLine(icon: "star", title: "Rate app", detail: "iOS decides when the rating prompt appears.", symbol: "")
        }
    }
    private func legal() -> some View {
        group("Privacy & contact") {
            web("Privacy link", symbol: "lock") { navigator.show(.privacy) }
            Divider()
            web("Contact", symbol: "envelope")
        }
    }
    private func web(_ name: String, symbol: String, offlineAction: (() -> Void)? = nil) -> some View {
        ArchiveLink(destination: GuideAddress.home, offlineAction: offlineAction) {
            GuideLine(icon: symbol, title: name, detail: "", symbol: "arrow.up.right")
        }
    }
    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(title).eyebrow()
            VStack(spacing: 0) { content() }.buttonStyle(LotPress()).plate()
        }
    }
    private func line(_ symbol: String, _ text: String, _ page: GuidePage) -> some View {
        Button { navigator.show(page) } label: { GuideLine(icon: symbol, title: text) }
    }
    private func about() { navigator.show(.about) }
    private func rate() {
        guard access?.offline != true else { ratingOffline = true; return }
        requestReview()
        reviewNotice = true
        Task { try? await Task.sleep(for: .seconds(3)); reviewNotice = false }
    }
}

struct AfterlotAbout: View {
    @Environment(LotCoordinator.self) private var navigator
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                masthead()
                paragraph("What stays behind?", "A cinema becomes a parking garage. A car plant loses an entire wing. Afterlot follows the buildings that outlive their first job, and the empty lots that keep the shape of one.")
                paragraph("Read the record", "Dates mark the use described in each history. Closing can mean the end of one business, even if part of the site stayed active. Image dates refer to the view shown.")
                paragraph("Research from here", "Buildings can be private, occupied or unsafe. Historical plans show past uses. They are unsuitable for navigation. Respect all access restrictions.")
                sourcesButton()
            }.insets().padding(.vertical, 20)
        }.lotSurface().navigationTitle("About")
    }
    @ViewBuilder private func masthead() -> some View {
        AfterlotMark().frame(width: 108)
        Text("Afterlot").font(Datum.title)
        Text("Version \(GuideAddress.version)").eyebrow(tint: Ink.orange)
    }
    private func sourcesButton() -> some View {
        Button(action: sources) { GuideLine(icon: "books.vertical", title: "Browse the sources") }
            .buttonStyle(LotPress()).plate()
    }
    private func sources() { navigator.show(.credits) }
}

struct ArchiveBibliography: View {
    @Environment(LotArchive.self) private var archive
    @Environment(LotCoordinator.self) private var navigator
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                paragraph("Image rights", "Each item lists its author and reuse terms. Photos may be scaled or cropped for display. Aerial crops use USDA NAIP imagery. Satellite views contain modified Copernicus Sentinel data for the years shown.")
                ForEach(citedSites()) { site in reference(site) }
            }.insets().padding(.vertical, 20)
        }.lotSurface().navigationTitle("Sources & credits")
    }
    private func citedSites() -> [LotSite] {
        archive.sites.filter { !$0.photos.isEmpty || !$0.sources.isEmpty }
    }
    private func reference(_ site: LotSite) -> some View {
        Button { navigator.openIndex(site) } label: {
            GuideLine(icon: site.siteIcon(), title: site.name, detail: site.place())
        }.plate().buttonStyle(LotPress())
    }
}

struct LotPrivacy: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                paragraph("Your research stays local", "Afterlot collects no personal data. There is no account, tracking, advertising or analytics. Notes, bookmarks, site records and timelines live on this device. Selected photos are copied into private app storage.")
                paragraph("You choose what leaves", "The built-in archive works offline. You choose which records to export or share and where to send them.")
                paragraph("External services", "Websites you open and Apple’s system rating service have their own privacy policies.")
                paragraph("Removal", "Manage individual records in Library and Timelines, or choose Settings → On-device data → Erase personal data. External copies you shared are unaffected.")
            }.insets().padding(.vertical, 18)
        }.lotSurface().navigationTitle("Data policy")
    }
}

struct FieldManual: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 21) {
                paragraph("Research a year", "In Explore, tap the clock above the site list. Move the year slider to study the original operating periods and significant events.")
                paragraph("Compare a pair", "Choose a site and tap Compare. Aerial views show a detailed footprint. Satellite views cover more of the neighborhood. Street images may use different viewpoints. Tap either date below the image to switch photographs.")
                paragraph("Inspect the plans", "Scroll to Plans & footprint. Tap numbered zones to see what the outline follows. Michigan Central Station and Packard also have historical floor plans. Pinch or double-tap to zoom in the image viewer.")
                paragraph("Keep a collection", "Hold a site card, choose Add to collection, then select or create a collection. The bookmark saves a site separately. Open a photo to bookmark just that frame.")
                paragraph("Start a local record", "Tap + in Explore, enter the site history and add selected photos. Edit or delete it from the site menu. Each date and photo can become part of a timeline.")
                paragraph("Reconstruct a story", "Tap Add to timeline under a historical event, or start with a whole site in Timelines. Add your own observations and label proposed changes. Share a reading copy or export the events as CSV.")
            }.insets().padding(.vertical, 18)
        }.lotSurface().navigationTitle("Field guide")
    }
}

private func paragraph(_ title: String, _ text: String) -> some View {
    VStack(alignment: .leading, spacing: 8) {
        Text(title).font(.title3.bold())
        Text(text).font(.body).foregroundStyle(Ink.muted).lineSpacing(5).textSelection(.enabled)
    }.frame(maxWidth: .infinity, alignment: .leading)
}

struct VesperPrefsRegistry {
    static let shared = VesperPrefsRegistry()

    @AppStorage("APP_STRUCT_TEXT") var text = ""
    @AppStorage("FIRST_LAUNCH") var isFirstLaunch = true
}
