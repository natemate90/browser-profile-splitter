import SwiftUI

struct ProfileRowView: View {
    let item: ProfileItem
    let icon: NSImage?
    let isOnSelection: Bool
    let reasonToWait: String?
    let repair: () -> Void
    let update: () -> Void
    let restart: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            picture.frame(width: 36, height: 36).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                Text(item.detail).font(.callout).foregroundStyle(.secondary).help(item.fullVersion ?? "")
                ForEach(item.warnings, id: \.self) { warning in
                    Label(warning, systemImage: "exclamationmark.triangle").font(.callout)
                        .foregroundStyle(isOnSelection ? Color.primary : .orange)
                }
                if item.repairFixesAWarning {
                    Button("Repair", action: repair).controlSize(.small).padding(.top, 2)
                        .disabled(reasonToWait != nil)
                        .help(reasonToWait ?? item.repairHelp)
                }
            }
            Spacer()
            state.font(.callout)
            renewal
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private var state: some View {
        if item.wasJustUpdated {
            Label("Updated", systemImage: "checkmark").foregroundStyle(isOnSelection ? Color.primary : .green)
        }
        if let status = item.status {
            if status == .updating {
                ProgressView().controlSize(.small).accessibilityHidden(true)
            }
            Text(status.text).foregroundStyle(colour(of: status)).help(item.statusHelp ?? "")
        }
    }

    @ViewBuilder
    private var renewal: some View {
        if item.canUpdate {
            Button("Update", action: update).controlSize(.small)
                .disabled(reasonToWait != nil)
                .help(reasonToWait ?? "Update \(item.title) without opening it")
        } else if item.needsRestart {
            Button("Quit and Reopen", action: restart).controlSize(.small)
                .disabled(reasonToWait != nil)
                .help(reasonToWait ?? item.restartHelp)
        }
    }

    private func colour(of status: ProfileItem.Status) -> Color {
        switch status {
        case .updating: return .primary
        case .updateReady: return isOnSelection ? .primary : .accentColor
        case .running, .runningWithUpdateReady: return .secondary
        }
    }

    @ViewBuilder
    private var picture: some View {
        if let icon {
            Image(nsImage: icon).resizable().interpolation(.high)
        } else {
            Image(systemName: "app.dashed").resizable().foregroundStyle(.secondary)
        }
    }
}
