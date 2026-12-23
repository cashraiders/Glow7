import SwiftUI

/// The same controls are reachable without manipulating the diagram or a mask.
/// For large type the menu keeps the canvas on screen at compact widths.
struct StudyModes<Choice: Hashable>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let options: [Choice]
    @Binding var selection: Choice
    let label: (Choice) -> String

    var body: some View {
        if typeSize.isAccessibilitySize {
            Menu {
                Picker("Mode", selection: $selection) {
                    ForEach(options, id: \.self) { item in
                        Text(label(item)).tag(item)
                    }
                }
            } label: {
                Label(label(selection), systemImage: "chevron.up.chevron.down")
                    .frame(maxWidth: .infinity, minHeight: Datum.minimumTarget).plate()
            }
        } else {
            HStack(spacing: Gap.s4) {
                ForEach(options, id: \.self) { item in
                    let selected = item == selection
                    Button { selection = item } label: {
                        Text(label(item))
                            .font(ArchiveType.control)
                            .lineLimit(1).minimumScaleFactor(0.75)
                            .foregroundStyle(selected ? Ink.night : Ink.text)
                            .frame(maxWidth: .infinity, minHeight: Datum.minimumTarget)
                            .background(selected ? Ink.orange : Ink.clear, in: .rect(cornerRadius: Corner.r11))
                            .contentShape(Rectangle())
                    }.buttonStyle(LotPress())
                        .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }.padding(Gap.s4).plate(radius: Datum.primaryRadius)
        }
    }
}
