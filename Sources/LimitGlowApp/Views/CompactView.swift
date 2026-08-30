import SwiftUI

struct CompactView: View {
    let expand: () -> Void

    var body: some View {
        Button(action: expand) {
            Color.black
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contentShape(Rectangle())
        .accessibilityLabel("Show usage")
    }
}
