import SwiftUI

struct ActivityMessagesView: View {
    @ObservedObject var activity: Activity
    var notice: Binding<String?> = .constant(nil)

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let problem = activity.problem {
                MessageRowView(symbol: "exclamationmark.triangle.fill", meaning: "Problem", tint: .red, text: problem,
                               dismiss: activity.dismissProblem)
            }
            ForEach(activity.warnings, id: \.self) { warning in
                MessageRowView(symbol: "exclamationmark.triangle", meaning: "Warning", tint: .orange, text: warning,
                               dismiss: nil)
            }
            if let text = notice.wrappedValue {
                MessageRowView(symbol: "info.circle", meaning: "Note", tint: .secondary, text: text) {
                    notice.wrappedValue = nil
                }
            }
        }
    }
}
