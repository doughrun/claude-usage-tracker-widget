import SwiftUI

/// One row in the usage display: SF Symbol icon, label, pill-shaped progress
/// bar, percentage, and a small reset-time line below.
///
/// Visual style mirrors macOS Batteries widget: thick pill bars with a subtle
/// inset track, semantic colors that adapt to dark/light automatically.
public struct BarRow: View {

    let symbolName: String
    let title: String
    let bar: UsageBar?
    let now: Date
    let compact: Bool

    public init(symbolName: String, title: String, bar: UsageBar?, now: Date = Date(), compact: Bool = false) {
        self.symbolName = symbolName
        self.title = title
        self.bar = bar
        self.now = now
        self.compact = compact
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: compact ? 1 : 2) {
            HStack(spacing: 8) {
                Image(systemName: symbolName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(width: 14)
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 4)
                if let bar {
                    PillBar(fraction: bar.percent)
                        .frame(height: 12)
                        .layoutPriority(1)
                    Text("\(Int((bar.percent * 100).rounded()))%")
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundStyle(.primary)
                        .frame(minWidth: 32, alignment: .trailing)
                } else {
                    PillBar(fraction: 0)
                        .frame(height: 12)
                        .layoutPriority(1)
                        .opacity(0.4)
                    Text("—")
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(minWidth: 32, alignment: .trailing)
                }
            }
            HStack(spacing: 0) {
                Spacer().frame(width: 22)
                Text(bar.map { ResetTimeFormatter.string(for: $0.resetsAt, now: now) } ?? " ")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct PillBar: View {
    let fraction: Double

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(Color.primary.opacity(0.10))
                Capsule(style: .continuous)
                    .fill(ThresholdColor.color(for: fraction))
                    .frame(width: max(2, geo.size.width * CGFloat(fraction)))
            }
        }
    }
}
