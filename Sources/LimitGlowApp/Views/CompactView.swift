import SwiftUI

struct CompactView: View {
    let expand: () -> Void

    var body: some View {
        Color.black
            .contentShape(Rectangle())
            .onTapGesture(perform: expand)
            .accessibilityLabel("Show usage")
            .accessibilityAddTraits(.isButton)
    }
}
