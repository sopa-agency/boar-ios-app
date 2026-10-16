import SwiftUI

/// The finished install: what is now on the iPhone.
struct SetupDoneSection: View {
    let flow: SetupFlow

    var body: some View {
        Section {
            if let m = flow.chosenModel {
                LabeledContent("Answer Model", value: m.friendlyName)
            }
            LabeledContent("Knowledge", value: flow.package.title)
            LabeledContent("Library") {
                Text("^[\(flow.indexTotal) article](inflect: true)")
                    .monospacedDigit()
            }
        } footer: {
            Text("Everything runs offline from now on.")
        }
    }
}
