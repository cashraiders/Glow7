import SwiftUI

struct LocalRecords: View {
    @Environment(LotNotebook.self) private var book
    @Environment(ChronicleLedger.self) private var ledger
    @Environment(LotArchive.self) private var archive
    @Environment(LotCoordinator.self) private var navigator
    @Environment(LotDeskStore.self) private var desk
    @State private var clearing = false
    @State private var resetting = false
    @State private var cleared = false
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Datum.inset) {
                Text("Your research").eyebrow()
                counts()
                TimelineTransfer()
                exportButton()
                history()
                cache()
                erase()
            }.insets().padding(.vertical, Gap.s18)
        }.lotSurface().navigationTitle("On-device data")
            .confirmationDialog("Clear recently viewed sites?", isPresented: $clearing, titleVisibility: .visible,
                                actions: historyActions)
            .alert("Erase all personal data?", isPresented: $resetting, actions: eraseActions, message: eraseMessage)
    }

    private func exportButton() -> some View {
        Button { navigator.show(.export) } label: {
            GuideLine(icon: "doc.plaintext", title: "Export research", detail: "Save a plain text copy")
        }.plate().buttonStyle(LotPress())
    }
    private func historyActions() -> some View {
        Button("Clear history", role: .destructive, action: book.clearRecent)
    }
    @ViewBuilder private func eraseActions() -> some View {
        Button("Cancel", role: .cancel) {}
        Button("Erase", role: .destructive, action: wipe)
    }
    private func eraseMessage() -> some View {
        Text("This removes local sites and photos, the device backup, timelines, notes, collections, bookmarks, saved searches, study progress and history. The built-in archive stays available.")
    }
    private func counts() -> some View {
        VStack(spacing: 0) {
            row(.personal, archive.personal().count)
            row(.bookmarks, book.saved.count)
            row(.albums, book.folders.count)
            row(.notes, book.notes.count)
            row(.images, book.frames.count)
            timelineRow()
        }.buttonStyle(LotPress()).plate()
    }
    private func timelineRow() -> some View {
        Button(action: navigator.showTimelines) {
            GuideLine(icon: "calendar", title: "Timelines", detail: timelineSummary())
        }
    }
    private func timelineSummary() -> String {
        [ChronicleWords.volumes(ledger.count), ChronicleWords.events(ledger.totalEntries())].joined(separator: " · ")
    }
    private func row(_ section: LibraryPage, _ count: Int) -> some View {
        Button { navigator.showLibrary(section) } label: {
            HStack {
                Label(section.rawValue, systemImage: section.symbol())
                Spacer()
                Text(String(count)).foregroundStyle(Ink.orange).monospacedDigit()
                Image(systemName: "chevron.right").font(ArchiveType.detail).foregroundStyle(Ink.muted)
            }.padding(Gap.s16).contentShape(Rectangle())
        }
    }
    private func history() -> some View {
        Button(action: confirmClear) {
            GuideLine(icon: "clock", title: "Clear recent sites", detail: "\(book.recent.count) records", symbol: "")
        }.buttonStyle(LotPress()).plate().disabled(book.recent.isEmpty).opacity(book.recent.isEmpty ? 0.6 : 1)
    }
    private func cache() -> some View {
        Button(action: releaseImages) {
            GuideLine(icon: "photo.stack", title: "Clear image cache", detail: cleared ? "Released cached previews." : "Frees memory and keeps all photos.", symbol: "")
        }.buttonStyle(LotPress()).plate()
    }
    private func erase() -> some View {
        Button("Erase personal data", role: .destructive, action: confirmErase)
            .frame(maxWidth: .infinity).padding(.vertical, Gap.s13)
    }
    private func confirmClear() { clearing = true }
    private func confirmErase() { resetting = true }
    private func releaseImages() {
        Task { await LotDecoder.shared.clear(); cleared = true }
    }
    private func wipe() {
        navigator.clearHistory()
        book.reset()
        do { try TimelinePackage.eraseBackup() }
        catch { ResearchNotice.shared.message = "The device backup could not be removed. Check storage and try again." }
        ledger.reset()
        archive.reset()
        desk.reset()
        LotDefaults.store.removeObject(forKey: "lot.completedStudies")
        cleared = true
    }
}
