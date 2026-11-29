import SwiftUI

struct SheetButtonsView: View {
    struct Confirm {
        let title: String
        var isDestructive = false
        let isAllowed: Bool
        let action: () -> Void
    }

    @ObservedObject var activity: Activity
    @ObservedObject var longWork: LongWork
    var cancelTitle = "Cancel"
    let confirm: Confirm?
    let cancel: () -> Void

    private var waitsForOtherWork: Bool { longWork.isRunning && !activity.isBusy }
    private var cancelIsTheDefault: Bool { confirm?.isDestructive ?? true }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ActivityMessagesView(activity: activity)
            HStack {
                status
                Spacer()
                cancelButton
                if let confirm { confirmButton(confirm) }
            }
            .padding()
        }
        .onExitCommand(perform: cancelUnlessBusy)
    }

    @ViewBuilder
    private var status: some View {
        if activity.isBusy {
            ProgressView().controlSize(.small)
            Text(activity.step ?? "Working…").foregroundStyle(.secondary).lineLimit(2)
        } else if confirm != nil, let reason = longWork.reasonToWait {
            Text(reason).foregroundStyle(.secondary).lineLimit(2)
        }
    }

    @ViewBuilder
    private var cancelButton: some View {
        let button = Button(cancelTitle, role: .cancel, action: cancel).disabled(activity.isBusy)
        if cancelIsTheDefault {
            button.keyboardShortcut(.defaultAction)
        } else {
            button.keyboardShortcut(.cancelAction)
        }
    }

    @ViewBuilder
    private func confirmButton(_ confirm: Confirm) -> some View {
        let isDisabled = !confirm.isAllowed || activity.isBusy || waitsForOtherWork
        if confirm.isDestructive {
            Button(confirm.title, role: .destructive, action: confirm.action).disabled(isDisabled)
        } else {
            Button(confirm.title, action: confirm.action).keyboardShortcut(.defaultAction).disabled(isDisabled)
        }
    }

    private func cancelUnlessBusy() {
        if !activity.isBusy { cancel() }
    }
}
