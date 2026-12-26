import Foundation

/// Pure, side-effect-free disk capacity and warning rules. Safe to test without macOS APIs.
enum DiskSpacePolicy {
    static func availableBytes(total: Int64, reportedFree: Int64) -> Int64 {
        guard total > 0 else { return 0 }
        return min(total, max(0, reportedFree))
    }

    static func freeFraction(total: Int64, free: Int64) -> Double {
        guard total > 0 else { return 1 }
        return Double(availableBytes(total: total, reportedFree: free)) / Double(total)
    }

    static func isLow(total: Int64, free: Int64, threshold: Int, eligible: Bool) -> Bool {
        guard eligible, threshold > 0, total > 0 else { return false }
        return freeFraction(total: total, free: free) * 100 < Double(threshold)
    }

    /// Once alerted, keep the alert armed until capacity rises above threshold + hysteresis.
    static func keepAlert(previouslyAlerted: Bool, low: Bool, freeFraction: Double,
                          threshold: Int, hysteresis: Int = 2) -> Bool {
        guard threshold > 0 else { return false }
        return low || (previouslyAlerted && freeFraction * 100 < Double(threshold + hysteresis))
    }
}
