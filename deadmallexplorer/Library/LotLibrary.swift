import SwiftUI

enum LibraryPage: String, CaseIterable, Identifiable {
    case bookmarks = "Saved", albums = "Collections", notes = "Notes", images = "Images", personal = "My sites", history = "Recent"
    var id: String { rawValue }
    func symbol() -> String {
        switch self {
        case .bookmarks: "bookmark"
        case .albums: "folder"
        case .notes: "note.text"
        case .images: "photo"
        case .personal: "building.2"
        case .history: "clock"
        }
    }
    func help() -> String {
        switch self {
        case .bookmarks: "Tap the bookmark on a site to keep its history and images here."
        case .albums: "Group sites by a city, architect or era you’re researching."
        case .notes: "Open a site or photo and use the pencil to keep an observation with its source."
        case .images: "Open any photo and tap its bookmark to save it to this shelf."
        case .personal: "Document a closed site with dates, a short history and photos from your library."
        case .history: "Sites you open will appear here, most recent first."
        }
    }
}

struct SavedFrame: Identifiable {
    let site: LotSite
    let layer: LotLayer
    let photo: LotPhoto
    var id: String { photo.file }
    func matches(_ words: [String]) -> Bool {
        [site.name, site.place(), photo.caption, photo.author, photo.yearLabel()].joined(separator: " ").containsWords(words)
    }
}

@Observable final class LibraryModel {
    var query = ""
    var confirmsClear = false
    var searching = false

    func frames(_ archive: LotArchive, _ book: LotNotebook) -> [SavedFrame] {
        let selected = book.frameIDs
        guard !selected.isEmpty else { return [] }
        var index: [String: SavedFrame] = [:]
        index.reserveCapacity(selected.count)
        for site in archive.sites {
            for layer in LotLayer.allCases {
                for photo in site.frames(layer) where selected.contains(photo.file) {
                    index[photo.file] = SavedFrame(site: site, layer: layer, photo: photo)
                }
            }
            if let plan = site.drawing, selected.contains(plan.file) {
                index[plan.file] = SavedFrame(site: site, layer: .street, photo: plan)
            }
        }
        let words = query.searchWords()
        return book.frames.compactMap { file in
            guard let shot = index[file], words.isEmpty || shot.matches(words) else { return nil }
            return shot
        }
    }
    func sites(_ page: LibraryPage, _ archive: LotArchive, _ book: LotNotebook) -> [LotSite] {
        let items: [LotSite]
        switch page {
        case .personal: items = archive.personal().reversed()
        case .history: items = archive.records(book.recent)
        default: items = archive.records(book.saved)
        }
        let words = query.searchWords()
        return words.isEmpty ? items : items.filter { $0.matches(words) }
    }
    func folders(_ book: LotNotebook) -> [LotFolder] {
        let words = query.searchWords()
        return words.isEmpty ? book.folders : book.folders.filter { $0.name.containsWords(words) }
    }
    func notes(_ archive: LotArchive, _ book: LotNotebook) -> [LotMemo] {
        let words = query.searchWords()
        return words.isEmpty ? book.notes : book.notes.filter { $0.matches(words, archive: archive) }
    }
    func toggleSearch() { searching.toggle(); clear() }
    func clear() { query = "" }
    func confirmClear() { confirmsClear = true }
}

struct LotLibrary: View {
    @Environment(LotArchive.self) private var archive
    @Environment(LotCoordinator.self) private var navigator
    @Environment(LotNotebook.self) private var book
    @State private var model = LibraryModel()
    private var page: LibraryPage { navigator.libraryPage }

    var body: some View {
        @Bindable var model = model
        ScrollView {
            VStack(alignment: .leading, spacing: Datum.inset) {
                heading().insets()
                DeskDigestCard().insets()
                tabs()
                if model.searching { LotSearch(query: $model.query, hint: "Search \(page.rawValue.lowercased())", focus: true).insets() }
                contents().insets()
            }.padding(.top, Datum.gutter).padding(.bottom, Gap.s30)
        }.lotSurface().toolbar(.hidden, for: .navigationBar)
            .scrollDismissesKeyboard(.immediately)
            .onChange(of: page) { _, _ in model.clear() }
            .confirmationDialog("Clear recently viewed sites?", isPresented: $model.confirmsClear, titleVisibility: .visible) {
                Button("Clear history", role: .destructive, action: book.clearRecent)
            }
    }

    private func heading() -> some View {
        HStack(spacing: Gap.s10) {
            Text("Library").font(Datum.title).tracking(LetterSpacing.title)
            Spacer()
            RoundKey(title: model.searching ? "Close search" : "Search library",
                     icon: model.searching ? "xmark" : "magnifyingglass", action: model.toggleSearch)
            Menu {
                Button("New collection", systemImage: "folder.badge.plus", action: createFolder)
                Button("New site", systemImage: "building.2", action: addSite)
            } label: {
                Image(systemName: "plus").font(ArchiveType.headline).frame(width: Datum.minimumTarget, height: Datum.minimumTarget)
                    .background(Ink.raised, in: Circle()).foregroundStyle(Ink.orange)
            }.accessibilityLabel("Add to library")
        }
    }

    private func tabs() -> some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal) {
                HStack(spacing: Gap.s9) {
                    ForEach(LibraryPage.allCases) { section in
                        Button { change(section) } label: {
                            LotChip(title: section.rawValue, icon: section.symbol(), selected: section == page)
                        }.buttonStyle(LotPress()).id(section)
                    }
                }.insets()
            }.scrollIndicators(.hidden)
                .onChange(of: page, initial: true) { _, next in reader.scrollTo(next, anchor: .center) }
        }
    }

    @ViewBuilder private func contents() -> some View {
        switch page {
        case .albums: collections(model.folders(book))
        case .images: contactSheet(model.frames(archive, book))
        case .notes: notebook(model.notes(archive, book))
        default: records(model.sites(page, archive, book))
        }
    }
    @ViewBuilder private func records(_ records: [LotSite]) -> some View {
        if records.isEmpty { empty() }
        else {
            if page == .history { Button("Clear recent sites", action: model.confirmClear).font(ArchiveType.secondary) }
            SiteShelf(sites: records)
        }
    }

    @ViewBuilder private func collections(_ folders: [LotFolder]) -> some View {
        if folders.isEmpty { empty() }
        else {
            LazyVStack(spacing: Datum.gutter) {
                ForEach(folders) { item in
                    Button { navigator.openFolder(item) } label: {
                        FolderCover(folder: item)
                    }.buttonStyle(LotPress()).contextMenu {
                        Button("Edit collection", systemImage: "pencil") { navigator.editFolder(item) }
                    }
                }
            }
        }
    }

    @ViewBuilder private func notebook(_ notes: [LotMemo]) -> some View {
        if notes.isEmpty { empty() }
        else {
            LazyVStack(spacing: Datum.gutter) {
                ForEach(notes) { note in
                    if let site = archive.site(note.siteID) { MemoCard(note: note, site: site, showSite: true) }
                }
            }
        }
    }

    @ViewBuilder private func contactSheet(_ shots: [SavedFrame]) -> some View {
        if shots.isEmpty { empty() }
        else {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 146), spacing: Datum.gutter)], spacing: Gap.s14) {
                ForEach(shots) { shot in
                    VStack(alignment: .leading, spacing: Gap.s7) {
                        FrameTile(site: shot.site, photo: shot.photo, layer: shot.layer)
                        Button { navigator.open(shot.site) } label: {
                            Text(shot.site.name).font(ArchiveType.secondaryMedium).multilineTextAlignment(.leading)
                        }
                    }
                }
            }
        }
    }

    private func empty() -> some View {
        VStack(spacing: Gap.s16) {
            if model.query.trimmed().isEmpty {
                illustration()
                Text(page.rawValue).font(Datum.heading)
                Text(explanation()).foregroundStyle(Ink.muted).lineSpacing(Gap.s4).multilineTextAlignment(.center)
                emptyAction().buttonStyle(LotPrimaryStyle()).padding(.top, Gap.s7)
            } else {
                LotHint(icon: "magnifyingglass", headline: "No matches", detail: "Try a shorter search.")
                Button("Clear search", action: model.clear)
            }
        }.frame(maxWidth: .infinity).padding(.horizontal, Gap.s18).padding(.top, Gap.s34)
    }

    private func illustration() -> some View {
        ZStack {
            printView("packard-2009.jpg", angle: -14, x: -40)
            printView("kings-2015.jpg", angle: 12, x: 40)
            Image(systemName: page.symbol()).font(ArchiveType.panelTitle).foregroundStyle(Ink.night)
                .frame(width: Datum.buttonHeight, height: Datum.buttonHeight).background(Ink.orange, in: Circle())
                .overlay(Circle().strokeBorder(Ink.night, lineWidth: 3)).offset(y: 46)
        }.frame(height: 166).accessibilityHidden(true)
    }
    private func printView(_ file: String, angle: Double, x: CGFloat) -> some View {
        LotImage(file: file, pixels: 420).frame(width: 116, height: 106)
            .clipShape(.rect(cornerRadius: Corner.r8)).padding(Gap.s5).padding(.bottom, Gap.s10)
            .plate(Ink.text, radius: Corner.r11).shadow(color: Datum.paperShadow, radius: Datum.softShadowRadius)
            .rotationEffect(.degrees(angle)).offset(x: x)
    }
    private func explanation() -> String {
        page == .history && !book.keepsHistory ? "Recently viewed sites are turned off. Enable them here or in Settings." : page.help()
    }
    @ViewBuilder private func emptyAction() -> some View {
        switch page {
        case .albums: Button("Create collection", action: createFolder)
        case .personal: Button("Add site", action: addSite)
        case .history where !book.keepsHistory: Button("Enable history") { book.setHistory(true) }
        default: Button("Explore archive", action: navigator.browse)
        }
    }
    private func createFolder() { navigator.editFolder() }
    private func addSite() { navigator.edit() }
    private func change(_ next: LibraryPage) { navigator.libraryPage = next }
}
