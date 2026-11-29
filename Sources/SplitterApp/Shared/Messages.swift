import SwiftUI

struct Messages: View {
    @ObservedObject var activity: Activity
    var notice: Binding<String?> = .constant(nil)

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let problem = activity.problem {
                MessageRow(symbol: "exclamationmark.triangle.fill", tint: .red, text: problem) {
                    activity.problem = nil
                }
            }
            ForEach(activity.warnings, id: \.self) { warning in
                MessageRow(symbol: "exclamationmark.triangle", tint: .orange, text: warning, dismiss: nil)
            }
            if let text = notice.wrappedValue {
                MessageRow(symbol: "info.circle", tint: .secondary, text: text) {
                    notice.wrappedValue = nil
                }
            }
        }
    }
}
