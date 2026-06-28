import SwiftUI

/// Maps a usage percentage (0.0 ... 1.0) to its threshold color.
///
///   < 50%   green
///   50-74%  yellow
///   75-99%  red
///   = 100%  primary  (black in light mode, white in dark — preserves the
///                     "maxed out" feel without becoming invisible)
public enum ThresholdColor {

    public static func color(for fraction: Double) -> Color {
        let percent = Int((fraction * 100).rounded(.down))
        switch percent {
        case ..<50:    return .green
        case 50..<75:  return .yellow
        case 75..<100: return .red
        default:       return .primary
        }
    }
}
