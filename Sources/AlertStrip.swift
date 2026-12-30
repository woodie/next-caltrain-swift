import SwiftUI

/// A train's alert, scrolling across the home screen above the circle.
struct AlertStrip: View {
    let text: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()
    @State private var textWidth: CGFloat = 0

    private let pointsPerSecond: CGFloat = 80

    var body: some View {
        if reduceMotion {
            label
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 16)
        } else {
            GeometryReader { strip in
                TimelineView(.animation) { timeline in
                    label
                        .lineLimit(1)
                        .fixedSize()
                        .onGeometryChange(for: CGFloat.self, of: \.size.width) { textWidth = $0 }
                        .offset(x: position(at: timeline.date, stripWidth: strip.size.width))
                }
            }
            .frame(height: 32)
            .clipped()
        }
    }

    private var label: some View {
        Text(text)
            .foregroundColor(.appText)
            .font(.system(size: AppStyle.fontOrigin, weight: .regular))
    }

    // Enters at the right edge, leaves at the left, and starts over.
    private func position(at date: Date, stripWidth: CGFloat) -> CGFloat {
        let traveled = CGFloat(max(0, date.timeIntervalSince(start))) * pointsPerSecond
        return stripWidth - traveled.truncatingRemainder(dividingBy: max(1, stripWidth + textWidth))
    }
}
