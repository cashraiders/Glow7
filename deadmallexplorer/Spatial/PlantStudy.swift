import AVFAudio
import Foundation
import SwiftUI
import StoreKit

/// Stages a research question without creating a timeline until the user confirms.
struct PlantSequence {
    let site: LotSite
    var years: Set<Int> = [1958, 2019, 2024]

    var entries: [ChronicleEntry] {
        site.events.filter { years.contains($0.year) }.sorted { $0.year < $1.year }.map { .imported($0, from: site) }
    }

    mutating func toggle(_ year: Int) {
        if !years.insert(year).inserted { years.remove(year) }
    }

    func save(to ledger: ChronicleLedger) throws -> UUID {
        let records = entries
        guard site.id == "packard", records.count >= 2, records.count == years.count else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return try ledger.create("Packard across the boulevard", summary: "A study of the Detroit plant and its changing footprint.", events: records)
    }
}

struct PlantViewport: View {
    @Environment(\.researchReduceMotion) private var quiet
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var lifecycle
    @State private var phase = ModelPhase.preparing
    @State private var reset = 0
    @State private var visible = false
    @State private var inFrame = true
    @State private var camera = PlantCameraState()
    @Binding var part: PlantPart?
    let bridge: Bool
    var overview = false

    var body: some View {
        ZStack {
            Ink.panel
            if visible && inFrame && lifecycle == .active && phase != .unavailable {
                PlantScene(part: $part, phase: $phase, bridgePresent: bridge, reset: reset,
                           reduced: quiet, overview: overview, cameraState: camera)
            }
            if phase == .preparing { ProgressView("Opening model").allowsHitTesting(false) }
            if phase == .unavailable {
                VStack(spacing: Gap.s10) {
                    Image(systemName: "cube.transparent").font(ArchiveType.display).foregroundStyle(Ink.orange)
                    Text("3D view unavailable").font(ArchiveType.headline)
                    Text("Use the section list or site plan.").foregroundStyle(Ink.muted)
                    Button("Try again") { phase = .preparing }.frame(minHeight: Datum.minimumTarget)
                }
            }
        }
        .aspectRatio(overview ? 1.60 : 1.26, contentMode: .fit)
        .overlay(alignment: .topTrailing) {
            RoundKey(title: "Reset view", icon: "arrow.counterclockwise", overlay: true) {
                part = nil
                reset += 1
            }.padding(Gap.s9)
        }
        .overlay(alignment: .bottomLeading) {
            if phase == .visible && !typeSize.isAccessibilitySize {
                cameraHint.padding(.horizontal, Gap.s10).padding(.vertical, Gap.s7)
                    .background(Datum.modelShadow, in: Capsule()).padding(Gap.s10).allowsHitTesting(false)
            }
        }
        .clipShape(.rect(cornerRadius: Datum.sceneRadius))
        .overlay(RoundedRectangle(cornerRadius: Datum.sceneRadius).strokeBorder(Ink.rule.opacity(0.6)))
        .background {
            GeometryReader { proxy in
                let intersects = proxy.bounds(of: .scrollView)?.intersects(proxy.frame(in: .local)) ?? true
                Color.clear.onChange(of: intersects, initial: true) { _, value in inFrame = value }
            }
        }
        .onAppear { visible = true }
        .onDisappear { visible = false; phase = .preparing }
        .onChange(of: inFrame) { if !inFrame { phase = .preparing } }
        .onChange(of: lifecycle) { _, value in if value != .active { phase = .preparing } }
        if typeSize.isAccessibilitySize {
            cameraHint.fixedSize(horizontal: false, vertical: true)
                .opacity(phase == .visible ? 1 : 0)
        }
    }

    private var cameraHint: some View {
        Label(part?.title ?? "Drag to rotate", systemImage: part == nil ? "rotate.3d" : "scope")
            .font(ArchiveType.annotation)
    }
}

struct PlantFeature: View {
    @Environment(LotCoordinator.self) private var navigation
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var part: PlantPart?
    let site: LotSite

    var body: some View {
        VStack(alignment: .leading, spacing: Datum.gutter) {
            HStack {
                Label(typeSize.isAccessibilitySize ? "Detroit\n3D study" : "Detroit  /  3D study", systemImage: "cube")
                    .eyebrow(tint: Ink.orange)
                Spacer()
                LotBookmark(site: site, overlay: false)
            }
            PlantViewport(part: $part, bridge: true, overview: true)
            Text(site.name).font(Datum.heading).tracking(LetterSpacing.plant).accessibilityAddTraits(.isHeader)
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: Gap.s10)) : AnyLayout(HStackLayout(spacing: Gap.s10))
            layout {
                Button { navigation.go(.plant(part)) } label: {
                    Label("Inspect model", systemImage: "viewfinder")
                }.buttonStyle(LotPrimaryStyle()).accessibilityIdentifier("open.study")
                Button { navigation.open(site) } label: {
                    Label("History", systemImage: "clock").font(ArchiveType.headline)
                        .padding(.horizontal, Gap.s14).frame(minHeight: Datum.buttonHeight).plate(Ink.raised, radius: Datum.primaryRadius)
                }.buttonStyle(LotPress())
            }
        }.insets()
    }
}

struct PlantStudy: View {
    @Environment(LotCoordinator.self) private var navigation
    @Environment(LotNotebook.self) private var notebook
    @Environment(ChronicleLedger.self) private var ledger
    @Environment(\.requestReview) private var review
    @Environment(\.researchReduceMotion) private var quiet
    @AppStorage("lot.completedStudies") private var savedCount = 0
    @AppStorage("lot.sound") private var sound = false
    @State private var selection: PlantPart?
    @State private var intact = true
    @State private var sequence: PlantSequence
    @State private var failure = false
    @State private var created: UUID?
    private var site: LotSite { sequence.site }

    init(site: LotSite, part: PlantPart?) {
        _selection = State(initialValue: part)
        _sequence = State(initialValue: PlantSequence(site: site))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Gap.s16) {
                Text("Packard  /  Detroit").eyebrow(tint: Ink.orange)
                PlantViewport(part: $selection, bridge: intact)
                controls()
                explanation()
                references()
                Divider()
                dates()
            }.insets().padding(.vertical, Datum.gutter).padding(.bottom, Gap.s24)
        }
        .lotSurface().navigationTitle("Factory study")
        .onAppear { notebook.visit(site.id) }
        .sensoryFeedback(.selection, trigger: selection)
        .alert("Couldn’t save this study", isPresented: $failure) {
            Button("OK", role: .cancel) {}
        } message: { Text("Check your storage and try again. Your selection is still here.") }
    }

    private func controls() -> some View {
        VStack(spacing: Datum.gutter) {
            Picker("Bridge state", selection: $intact) {
                Text("Before 2019").tag(true)
                Text("After collapse").tag(false)
            }.pickerStyle(.segmented).onChange(of: intact) { selection = .bridge }
            Menu {
                Button("Whole site") { selection = nil }
                ForEach(PlantPart.allCases) { part in
                    Button(part.title, systemImage: part == selection ? "checkmark" : "cube") { selection = part }
                }
            } label: {
                HStack {
                    Image(systemName: "square.3.layers.3d").foregroundStyle(Ink.orange)
                        .phaseAnimator([false, true], trigger: selection) { [quiet] layers, expanded in
                            layers.scaleEffect(expanded && !quiet ? Datum.Motion.sectionScale : 1)
                        } animation: { _ in quiet ? nil : Datum.Motion.sectionPulse }
                    Text(selection?.title ?? "Whole site").font(ArchiveType.headline)
                    Spacer()
                    Image(systemName: "chevron.up.chevron.down").font(ArchiveType.secondary)
                }.padding(.horizontal, Gap.s16).frame(minHeight: Datum.rowHeight).plate()
            }.accessibilityLabel("Select section").accessibilityValue(selection?.title ?? "Whole site")
        }
    }

    private func explanation() -> some View {
        VStack(alignment: .leading, spacing: Gap.s8) {
            if selection == .bridge {
                Text(intact ? "Across East Grand Boulevard" : "A gap over the road")
                    .font(Datum.heading)
                if let event = site.events.first(where: { $0.year == 2019 }) { Text(event.detail).lineSpacing(Gap.s3) }
            } else if let selection {
                Text(selection.zone.reading).lineSpacing(Gap.s3)
            } else {
                Text("Tap a building to inspect it. Switch dates to see what happened to the enclosed bridge.").lineSpacing(Gap.s3)
            }
            Text("Interpretive model, not to scale. Only the bridge changes between views.")
                .font(ArchiveType.detail).foregroundStyle(Ink.muted)
        }
    }

    private func references() -> some View {
        VStack(spacing: 0) {
            Button { navigation.go(.studyPlan(selection.flatMap { PlantPart.allCases.firstIndex(of: $0) })) } label: {
                GuideLine(icon: "map", title: "Open site plan", detail: selection?.zone.name ?? "Explore all five sections")
            }
            Divider()
            Button { navigation.compare(site, .satellite) } label: {
                GuideLine(icon: "globe.americas", title: "Compare satellite images",
                          detail: site.frames(.satellite).map { $0.yearLabel() }.joined(separator: " and "))
            }
            Divider()
            Button { navigation.open(site) } label: {
                GuideLine(icon: "books.vertical", title: "Read site history")
            }
        }.plate().buttonStyle(LotPress())
    }

    private func dates() -> some View {
        VStack(alignment: .leading, spacing: Gap.s9) {
            Text("Build a timeline").font(Datum.heading)
            Text("Choose at least two dates. You can edit the story in Timelines.").font(ArchiveType.secondary).foregroundStyle(Ink.muted)
            ForEach(site.events, id: \.year) { event in
                Button {
                    sequence.toggle(event.year)
                    created = nil
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: Datum.gutter) {
                        Image(systemName: sequence.years.contains(event.year) ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(sequence.years.contains(event.year) ? Ink.orange : Ink.muted)
                        Text(String(event.year)).font(ArchiveType.numericBody)
                        Text(event.title).frame(maxWidth: .infinity, alignment: .leading)
                    }.frame(minHeight: Datum.minimumTarget).contentShape(Rectangle())
                }.buttonStyle(LotPress())
                .scrollTransition(.interactive, axis: .vertical) { [quiet] content, phase in
                    content.opacity(quiet ? 1 : 1 - abs(phase.value) * 0.16)
                }
                .accessibilityAddTraits(sequence.years.contains(event.year) ? .isSelected : [])
            }
            if let created, ledger.volume(created) != nil {
                Button("Open saved timeline") { navigation.openTimeline(created) }.buttonStyle(LotPrimaryStyle())
            } else {
                Button("Save \(sequence.entries.count) events", action: save)
                    .buttonStyle(LotPrimaryStyle()).disabled(sequence.entries.count < 2)
                    .accessibilityIdentifier("save.study")
            }
        }
    }

    private func save() {
        do {
            let id = try sequence.save(to: ledger)
            created = id
            savedCount += 1
            if sound { StudyChime.play() }
            navigation.openTimeline(id)
            if savedCount == 3 && !LotDefaults.testing { review() }
        } catch { failure = true }
    }
}

private enum StudyChime {
    private static let player = AVAudioPlayerNode()
    private static let engine: AVAudioEngine = {
        let engine = AVAudioEngine()
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        return engine
    }()
    private static let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)

    /// A short two-note confirmation with a smooth attack, generated only on opt-in.
    static func play() {
        guard let format, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 11025),
              let samples = buffer.floatChannelData?[0] else { return }
        buffer.frameLength = buffer.frameCapacity
        for i in 0..<Int(buffer.frameLength) {
            let time = Double(i) / format.sampleRate
            let tone = sin(time * 1320 * .pi) + 0.6 * sin(time * 1980 * .pi)
            samples[i] = Float(0.13 * min(1, time * 200) * exp(-24 * time) * tone)
        }
        do {
            try AVAudioSession.sharedInstance().setCategory(.ambient)
            try engine.start()
            player.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { _ in
                Task { @MainActor in engine.stop() }
            }
            player.play()
        } catch {
            engine.stop()
            ResearchNotice.shared.message = "Your timeline was saved. The confirmation sound could not play."
        }
    }
}
