import SwiftUI

/// The finished install: what is now on the iPhone.
struct SetupDoneSection: View {
    let flow: SetupFlow

    var body: some View {
        Section {
            if let m = flow.chosenModel {
                LabeledContent("Answer model", value: shortModelLabel(m.label))
            }
            LabeledContent("Knowledge", value: flow.package.title)
            LabeledContent("Library") { Text("\(flow.indexTotal) articles ready to search") }
        } header: {
            Label("Everything runs offline from now on.", systemImage: "checkmark.seal.fill")
        }
    }
}
