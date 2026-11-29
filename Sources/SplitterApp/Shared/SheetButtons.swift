import SwiftUI

struct SheetButtons: View {
    @ObservedObject var activity: Activity
    var cancelTitle = "Cancel"
    let confirmTitle: String?
    let canConfirm: Bool
    let cancel: () -> Void
    let confirm: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Messages(activity: activity)
            HStack {
                if activity.isBusy {
                    ProgressView().controlSize(.small)
                    Text(activity.step ?? "Working…").foregroundStyle(.secondary).lineLimit(2)
                }
                Spacer()
                Button(cancelTitle, role: .cancel, action: cancel)
                    .keyboardShortcut(.cancelAction)
                    .disabled(activity.isBusy)
                if let confirmTitle {
                    Button(confirmTitle, action: confirm)
                        .keyboardShortcut(.defaultAction)
                        .disabled(!canConfirm || activity.isBusy)
                }
            }
            .padding()
        }
    }
}
