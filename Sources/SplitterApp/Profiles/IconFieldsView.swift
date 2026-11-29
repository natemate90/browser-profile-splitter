import SplitterCore
import SwiftUI

struct IconFieldsView: View {
    @Binding var colour: IconColour
    @Binding var label: String
    let usualLabel: String
    let labelProblem: String?
    @Environment(\.self) private var display

    var body: some View {
        Section("Icon") {
            ColorPicker("Colour", selection: pickedColour, supportsOpacity: false)
            TextField("Label", text: $label, prompt: Text(usualLabel))
            if let labelProblem {
                Text(labelProblem).font(.callout).foregroundStyle(.red)
            }
            Text("The label is drawn on the icon. A logo takes its place.")
                .font(.callout).foregroundStyle(.secondary)
        }
    }

    private var pickedColour: Binding<Color> {
        Binding(get: { Color(.sRGB, red: colour.red, green: colour.green, blue: colour.blue) },
                set: { picked in
                    let parts = picked.resolve(in: display)
                    colour = IconColour(red: Double(parts.red), green: Double(parts.green), blue: Double(parts.blue))
                })
    }
}
