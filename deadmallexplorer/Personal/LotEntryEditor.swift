import SwiftUI

struct LotEntryEditor: View {
    @Environment(LotArchive.self) private var archive
    @Environment(LotNotebook.self) private var notebook
    @Environment(LotCoordinator.self) private var coordinator
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var intake: EntryIntake
    @State private var discardPrompt = false
    @State private var deletionPrompt = false
    @State private var showLocation: Bool

    init(site: LotSite?) {
        _intake = State(initialValue: EntryIntake(site))
        _showLocation = State(initialValue: site?.hasCoordinates() == true)
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment: .leading, spacing: 26) {
                        identity()
                        dates()
                        narrative()
                        coordinatePanel()
                        EntryFilmstrip(intake: intake)
                            .id(EntryAnchor.images)
                        footer { submit(reader) }
                    }
                    .insets().padding(.vertical, 22)
                    .disabled(intake.saving)
                }
                .scrollDismissesKeyboard(.interactively)
                .lotSurface().navigationTitle(intake.origin == nil ? "New site" : "Edit site")
                .toolbar { controls { submit(reader) } }
            }
            .confirmationDialog("Discard changes?", isPresented: $discardPrompt, titleVisibility: .visible) {
                Button("Discard changes", role: .destructive, action: discard)
                Button("Keep editing", role: .cancel) {}
            }
            .alert("Photo storage", isPresented: warningBinding()) {
                Button("OK", role: .cancel) {}
            } message: { Text(intake.warning ?? "") }
        }
        .interactiveDismissDisabled(intake.dirty() || intake.busy())
        .onDisappear { intake.stop() }
    }

    private func warningBinding() -> Binding<Bool> {
        Binding(get: { intake.warning != nil }, set: { if !$0 { intake.warning = nil } })
    }

    private func identity() -> some View {
        @Bindable var intake = intake
        return VStack(alignment: .leading, spacing: 16) {
            Label("Personal archive", systemImage: "lock.fill").eyebrow(tint: Ink.orange)
            EntryText(label: "Site name", hint: "Name on the building", text: $intake.draft.name)
                .entryCheck(intake, .name)
            EntryText(label: "City or town", hint: "Locality", text: $intake.draft.city)
                .entryCheck(intake, .city)
            EntryText(label: "Region", hint: "State, province or country", text: $intake.draft.region, optional: true)
                .entryCheck(intake, .region)
            VStack(spacing: 0) {
                classification()
                Rectangle().fill(Ink.rule).frame(height: 1)
                condition()
            }.padding(.horizontal, 15).plate()
        }
    }

    private func classification() -> some View {
        @Bindable var intake = intake
        return Menu {
            Picker("Type", selection: $intake.draft.kind) {
                ForEach(LotKind.allCases) { kind in
                    Label(kind.rawValue, systemImage: kind.symbol()).tag(kind)
                }
            }
        } label: { choice("Type", selection: intake.draft.kind.rawValue, icon: intake.draft.kind.symbol()) }
    }

    private func condition() -> some View {
        @Bindable var intake = intake
        return Menu {
            Picker("Status", selection: $intake.draft.status) {
                ForEach(LotStatus.allCases) { condition in
                    Text(condition.description()).tag(condition)
                }
            }
        } label: { choice("Status", selection: intake.draft.status.description(), icon: "building.2") }
    }

    private func choice(_ label: String, selection: String, icon: String) -> some View {
        LabeledContent {
            HStack(spacing: 7) {
                Text(selection)
                Image(systemName: "chevron.up.chevron.down").font(.caption.bold())
            }.foregroundStyle(Ink.orange)
        } label: {
            Label(label, systemImage: icon).foregroundStyle(Ink.text)
        }
        .font(.subheadline.weight(.semibold))
        .frame(minHeight: 54).padding(.vertical, 3).contentShape(Rectangle())
    }

    private func dates() -> some View {
        @Bindable var intake = intake
        return VStack(alignment: .leading, spacing: 12) {
            Text("Years in use").font(Datum.heading)
            Text("Use the opening and closing years of the original business. You can add later changes in Timelines.")
                .font(.footnote).foregroundStyle(Ink.muted)
            pairLayout {
                EntryText(label: "Opened", hint: "YYYY", text: $intake.draft.opened, keyboard: .numberPad)
                EntryText(label: "Closed", hint: "YYYY", text: $intake.draft.closed, keyboard: .numberPad)
            }
        }.entryCheck(intake, .dates)
    }

    private var pairLayout: AnyLayout {
        typeSize >= .xxLarge
        ? AnyLayout(VStackLayout(alignment: .leading, spacing: Datum.gutter))
        : AnyLayout(HStackLayout(alignment: .top, spacing: Datum.gutter))
    }

    private func narrative() -> some View {
        @Bindable var intake = intake
        return VStack(alignment: .leading, spacing: 16) {
            EntryText(label: "History", hint: "What was here, and what became of it?", text: $intake.draft.history, rows: 4)
                .entryCheck(intake, .history)
            EntryText(label: "Source", hint: "https://", text: $intake.draft.source, optional: true, keyboard: .URL)
                .entryCheck(intake, .source)
        }
    }

    private func coordinatePanel() -> some View {
        @Bindable var intake = intake
        return DisclosureGroup(isExpanded: $showLocation) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Use decimal degrees. South and west are negative.")
                    .font(.footnote).foregroundStyle(Ink.muted)
                pairLayout {
                    EntryText(label: "Latitude", hint: "−90 to 90", text: $intake.draft.latitude, keyboard: .numbersAndPunctuation)
                    EntryText(label: "Longitude", hint: "−180 to 180", text: $intake.draft.longitude, keyboard: .numbersAndPunctuation)
                }
                if intake.draft.includesCoordinates() {
                    Button("Clear coordinates", action: clearCoordinates)
                        .font(.subheadline).frame(minHeight: 44)
                }
            }.padding(.top, 8)
        } label: {
            Label("Coordinates", systemImage: "scope").font(.headline)
                .frame(minHeight: 44)
                .accessibilityHint("Optional")
        }
        .entryCheck(intake, .coordinates)
    }

    private func clearCoordinates() {
        intake.draft.latitude = ""
        intake.draft.longitude = ""
    }

    private func footer(commit: @escaping () -> Void) -> some View {
        VStack(spacing: 12) {
            if intake.showIssues, let issue = intake.draft.firstIssue() {
                EntryWarning(text: issue.text)
            }
            Button(action: commit) {
                if intake.saving {
                    ProgressView().tint(Ink.night).accessibilityLabel("Saving site")
                } else {
                    Text(intake.origin == nil ? "Add to archive" : "Save changes")
                }
            }.buttonStyle(LotPrimaryStyle()).disabled(intake.busy())
            if let site = intake.origin, site.owned() { deleteAction(site) }
        }
    }

    private func deleteAction(_ site: LotSite) -> some View {
        Button(role: .destructive) { deletionPrompt = true } label: {
            Label("Delete site", systemImage: "trash")
                .foregroundStyle(Ink.red).frame(maxWidth: .infinity, minHeight: 48)
        }
        .disabled(intake.busy())
        .confirmationDialog("Delete \(site.name)?", isPresented: $deletionPrompt, titleVisibility: .visible) {
            Button("Delete site", role: .destructive) { delete(site) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes the site, its notes and local photo copies. Entries you copied into timelines will remain.")
        }
    }

    @ToolbarContentBuilder private func controls(commit: @escaping () -> Void) -> some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Cancel", action: cancel).disabled(intake.saving)
        }
        ToolbarItem(placement: .confirmationAction) {
            Button("Save", action: commit).disabled(intake.busy())
        }
        ToolbarItemGroup(placement: .keyboard) {
            Spacer()
            Button("Done", action: endTyping)
        }
    }

    private func endTyping() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    private func cancel() {
        if intake.dirty() || intake.processing { discardPrompt = true }
        else { dismiss() }
    }

    private func discard() {
        intake.stop()
        dismiss()
    }

    private func delete(_ site: LotSite) {
        guard site.owned() else { return }
        notebook.forget(site)
        archive.delete(site.id)
        coordinator.clearHistory()
        dismiss()
    }

    private func submit(_ reader: ScrollViewProxy) {
        endTyping()
        intake.showIssues = true
        if let issue = intake.draft.firstIssue() {
            if let file = issue.file { intake.choose(file) }
            if issue.anchor == .coordinates { showLocation = true }
            reader.scrollTo(issue.anchor, anchor: .top)
            UIAccessibility.post(notification: .announcement, argument: issue.text)
            return
        }
        Task {
            if let record = await intake.save(to: archive, notebook: notebook) {
                dismiss()
                if intake.origin == nil { coordinator.open(record) }
            }
        }
    }
}

struct EntryText: View {
    let label: String
    let hint: String
    @Binding var text: String
    var optional = false
    var keyboard: UIKeyboardType = .default
    var rows = 1

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline, spacing: 9) {
                Text(label).eyebrow()
                if optional { Text("Optional").font(.caption).foregroundStyle(Ink.muted) }
            }
            input()
                .accessibilityLabel(optional ? "\(label), optional" : label)
                .keyboardType(keyboard)
                .autocorrectionDisabled(rows == 1)
                .textInputAutocapitalization(keyboard != .default ? .never : rows > 1 ? .sentences : .words)
                .padding(.horizontal, 14).padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                .plate(Ink.raised.opacity(0.7), radius: 13)
        }
    }

    @ViewBuilder private func input() -> some View {
        let prompt = Text(hint).foregroundStyle(Ink.muted)
        if rows > 1 {
            TextField(label, text: $text, prompt: prompt, axis: .vertical)
                .lineLimit(rows...max(9, rows))
        } else {
            TextField(label, text: $text, prompt: prompt)
        }
    }
}

struct EntryWarning: View {
    let text: String
    var body: some View {
        Label(text, systemImage: "exclamationmark.circle")
            .font(.footnote).foregroundStyle(Ink.red).fixedSize(horizontal: false, vertical: true)
    }
}

private extension View {
    func entryCheck(_ intake: EntryIntake, _ anchor: EntryAnchor) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            self
            if intake.showIssues, let issue = intake.draft.firstIssue(), issue.anchor == anchor {
                EntryWarning(text: issue.text)
            }
        }.id(anchor)
    }
}
