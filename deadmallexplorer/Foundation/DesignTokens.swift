import SwiftUI

enum Ink {
    static let night = paint(0x131A24)
    static let panel = paint(0x182230)
    static let raised = paint(0x293A50)
    static let orange = paint(0xFF6B2B)
    static let ember = paint(0xF57C00)
    static let text = paint(0xF8F9FC)
    static let muted = paint(0xB0BFD1)
    static let rule = paint(0x3B4D63)
    static let mint = paint(0x84E2BC)
    static let blue = paint(0x8ABFFA)
    static let red = paint(0xFF9289)
    static let shade = paint(0x040B15)
    static let sun = paint(0xFFD49D)
    static let clear = Color.clear

    private static func paint(_ hex: Int) -> Color {
        Color(red: Double(hex >> 16) / 255, green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255)
    }
}

enum Datum {
    static let inset: CGFloat = 20
    static let radius: CGFloat = 18
    static let gutter: CGFloat = 12
    static let title = Font.system(.largeTitle, design: .default, weight: .bold)
    static let heading = Font.system(.title2, weight: .bold)
    static let label = Font.system(.caption, design: .monospaced, weight: .semibold)
    static let micro = Font.system(.caption2, design: .monospaced, weight: .bold)
    static let veil = LinearGradient(colors: [Ink.shade.opacity(0.42), Ink.clear, Ink.shade.opacity(0.92)],
                                     startPoint: .top, endPoint: .bottom)
}

extension Datum {
    static let minimumTarget: CGFloat = 44
    static let buttonHeight: CGFloat = 52
    static let primaryRadius: CGFloat = 15
    static let sceneRadius: CGFloat = 23
    static let cameraDuration = 0.32
    static let modelLight: Float = 1750
    static let modelShadow = Ink.shade.opacity(0.65)
    static let selectionColor = UIColor(Ink.orange)
    static let selectionRoughness: Float = 0.72
}

private struct ResearchMotionKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var researchReduceMotion: Bool {
        get { accessibilityReduceMotion || self[ResearchMotionKey.self] }
        set { self[ResearchMotionKey.self] = newValue }
    }
}

extension Datum {
    static let modelBackground = UIColor(Ink.panel)
    static let modelSunPosition = SIMD3<Float>(-5, 9, 6)
    static let selectionEmission: Float = 0.62
    static let selectionIsMetallic = false

    // Positions use the imported model's Y-up frame. Orbit angles are in radians.
    static let modelFocus = SIMD3<Float>(0, 0.64, 0)
    static let modelDistance: Float = 15.4
    static let modelYaw: Float = 0.44
    static let modelPitch: Float = 0.47
    static let modelYawPerPoint: Float = 0.009
    static let modelPitchPerPoint: Float = 0.008
    static let modelPitchRange: ClosedRange<Float> = 0.08...1.43
    static let modelZoomRange: ClosedRange<Float> = 0.77...3.2
    static let modelInitialZoom: Float = 1
    static let overviewSelectionZoom: Float = 1.21
    static let sectionSelectionZoom: Float = 1.68
    static let bridgeSelectionZoom: Float = 2.45
    static let overviewFieldOfViewDegrees: Float = 23
    static let studyFieldOfViewDegrees: Float = 29
}


extension Datum {
    /// Contrast and gesture increments for the interactive photographic overlay.
    enum Reveal {
        static let background = UIColor(Ink.panel)
        static let foreground = UIColor(Ink.text)
        static let ruleWidth: CGFloat = 2
        static let shadowColor = UIColor(Ink.shade).cgColor
        static let shadowRadius: CGFloat = 4
        static let shadowOpacity: Float = 0.8
        static let shadowOffset = CGSize.zero
        static let handleTint = UIColor(Ink.night)
        static let handleFill = Datum.selectionColor
        static let handleRadius = Datum.minimumTarget / 2
        static let messageStyle: UIFont.TextStyle = .callout
        static let spinnerStyle: UIActivityIndicatorView.Style = .medium
        static let adjustment: Double = 0.1
    }

    /// The visible pin is smaller than its interactive target. The remaining
    /// measurements describe points on the screen, independent of plan scale.
    enum Trace {
        static let pinSize = CGSize(width: Datum.minimumTarget, height: Datum.minimumTarget)
        static let pinDiameter: CGFloat = 30
        static let pinRing = CGRect(x: (pinSize.width - pinDiameter) / 2,
                                    y: (pinSize.height - pinDiameter) / 2,
                                    width: pinDiameter, height: pinDiameter)
        static let pinFont = UIFont.monospacedDigitSystemFont(ofSize: 13, weight: .bold)
        static let base = UIColor(Ink.night)
        static let contrast = UIColor(Ink.text)
        static let accent = Datum.selectionColor
        static let blueprint = UIColor(Ink.blue)
        static let selectedRing = UIColor(Ink.sun).cgColor
        static let thinWidth: CGFloat = 1
        static let emphasisWidth: CGFloat = 2
        static let areaFill = blueprint.withAlphaComponent(0.14).cgColor
        static let landmarkLine = blueprint.withAlphaComponent(0.35).cgColor
        static let landmarkDash: [CGFloat] = [4, 3]
        static let landmarkFill = blueprint.withAlphaComponent(0.08).cgColor
        static let landmarkBorder = blueprint.withAlphaComponent(0.55).cgColor
        static let aerialOutline = UIColor(Ink.shade).withAlphaComponent(0.72).cgColor
        static let aerialWidth: CGFloat = 3
        static let selectedAerialWidth: CGFloat = 4
        static let boundaryWidth: CGFloat = 1.2
        static let aerialSelection = accent.withAlphaComponent(0.17).cgColor
        static let planSelection = accent.withAlphaComponent(0.26).cgColor
        static let hatchColor = accent.withAlphaComponent(0.6).cgColor
        static let hatchPitch: CGFloat.Stride = 6
        static let spanBackingWidth: CGFloat = 3.5
        static let spanDash: [CGFloat] = [5, 3]
        static let endpointDiameter: CGFloat = 8
    }
}

extension Datum {
    enum Motion {
        static let introduction = Animation.easeInOut(duration: 0.3)
        static let editing = Animation.easeInOut(duration: 0.32)
        static let paging = Animation.easeInOut
        static let tracker = Animation.easeInOut(duration: 0.24)
        static let scanDuration = 1.18
        static let sampleInterval = 1.0 / 30
        static let scanTravel: CGFloat = 140
        static let bookmarkDown = 0.085
        static let bookmarkUp = 0.12
        static let bookmarkSettle = 0.14
        static let bookmarkMin: CGFloat = 0.92
        static let bookmarkMax: CGFloat = 1.08
        static let sectionPulse = Animation.easeInOut(duration: 0.15)
        static let sectionScale: CGFloat = 1.2
        static let printZoom: CGFloat = 0.08
    }

    static let tourTrackWidth: CGFloat = 26
    static let tourTrackHeight: CGFloat = 3
    static let softShadowRadius: CGFloat = 8
    static let paperShadow = Ink.shade.opacity(0.55)
    static let scanShadow = Ink.ember
    static let searchHeight: CGFloat = 48
    static let rowHeight: CGFloat = 50
    static let editorRowHeight: CGFloat = 54
    static let addButtonSize: CGFloat = 46
}

// Spacing and corner scales in points. Preserve the existing archive layout at standard text size.
enum Gap {
    static let s2: CGFloat = 2
    static let s3: CGFloat = 3
    static let s4: CGFloat = 4
    static let s5: CGFloat = 5
    static let s6: CGFloat = 6
    static let s7: CGFloat = 7
    static let s8: CGFloat = 8
    static let s9: CGFloat = 9
    static let s10: CGFloat = 10
    static let s11: CGFloat = 11
    static let s13: CGFloat = 13
    static let s14: CGFloat = 14
    static let s15: CGFloat = 15
    static let s16: CGFloat = 16
    static let s17: CGFloat = 17
    static let s18: CGFloat = 18
    static let s19: CGFloat = 19
    static let s21: CGFloat = 21
    static let s22: CGFloat = 22
    static let s24: CGFloat = 24
    static let s26: CGFloat = 26
    static let s28: CGFloat = 28
    static let s30: CGFloat = 30
    static let s32: CGFloat = 32
    static let s33: CGFloat = 33
    static let s34: CGFloat = 34
}

enum Corner {
    static let r4: CGFloat = 4
    static let r7: CGFloat = 7
    static let r8: CGFloat = 8
    static let r9: CGFloat = 9
    static let r10: CGFloat = 10
    static let r11: CGFloat = 11
    static let r12: CGFloat = 12
    static let r13: CGFloat = 13
    static let r14: CGFloat = 14
    static let r16: CGFloat = 16
    static let r24: CGFloat = 24
}

enum ArchiveType {
    static let detail = Font.footnote
    static let headline = Font.headline
    static let secondary = Font.subheadline
    static let control = Font.subheadline.weight(.semibold)
    static let emphasis = Font.subheadline.bold()
    static let panelTitle = Font.title3.bold()
    static let detailBold = Font.footnote.bold()
    static let display = Font.largeTitle
    static let detailStrong = Font.footnote.weight(.semibold)
    static let numericHeading = Font.headline.monospacedDigit()
    static let body = Font.body
    static let heading = Font.title2
    static let captionBold = Font.caption.bold()
    static let numericDetail = Font.footnote.monospacedDigit()
    static let caption = Font.caption
    static let secondaryMedium = Font.subheadline.weight(.medium)
    static let annotation = Font.caption.weight(.medium)
    static let detailMedium = Font.footnote.weight(.medium)
    static let primaryMedium = Font.body.weight(.medium)
    static let smallest = Font.caption2
    static let displayBold = Font.title.bold()
    static let headlineBold = Font.headline.bold()
    static let title = Font.title
    static let section = Font.title3
    static let credit = Font.caption2.weight(.bold)
    static let filterIcon = Font.system(size: 18, weight: .semibold)
    static let wordmark = Font.system(size: 43, weight: .bold)
    static let smallIcon = Font.system(size: 12, weight: .semibold)
    static let clockYear = Font.system(size: 44, weight: .bold, design: .monospaced)
    static let layoutIcon = Font.system(size: 17, weight: .semibold)
    static let eventYear = Font.system(.title2, design: .monospaced, weight: .semibold)
    static let period = Font.system(.title3, design: .monospaced, weight: .bold)
    static let smallIconBold = Font.system(size: 12, weight: .bold)
    static let numericTitle = Font.system(.title2, design: .monospaced, weight: .bold)
    static let numericLabel = Font.system(.subheadline, design: .monospaced, weight: .bold)
}

extension ArchiveType {
    static let numericBody = Font.body.monospacedDigit().weight(.medium)
    static let numericMeasurement = Font.subheadline.monospacedDigit().bold()
    static let numericStat = Font.title2.bold().monospacedDigit()
}

enum LetterSpacing {
    static let title: CGFloat = -0.9
    static let heading: CGFloat = -0.4
    static let wordmark: CGFloat = -1.6
    static let tour: CGFloat = -0.7
    static let eyebrow: CGFloat = 1.05
    static let badge: CGFloat = 0.6
    static let section: CGFloat = -0.45
    static let masthead: CGFloat = -1.3
    static let kind: CGFloat = 0.7
    static let site: CGFloat = -0.35
    static let drawing: CGFloat = 0.8
    static let plant: CGFloat = -0.5
    static let timeline: CGFloat = -0.65
    static let milestone: CGFloat = -0.2
}
