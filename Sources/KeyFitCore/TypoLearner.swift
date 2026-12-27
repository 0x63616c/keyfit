import Foundation

/// Tracks letter -> Backspace -> neighbor-letter sequences and nudges the intended key
/// toward where the user's thumb actually landed ("blames itself for your typos").
public struct TypoLearner: Sendable {
    public struct RecentTap: Sendable {
        public let letter: String
        public let normalizedPoint: Point2D
        public let timestamp: TimeInterval

        public init(letter: String, normalizedPoint: Point2D, timestamp: TimeInterval) {
            self.letter = letter.lowercased()
            self.normalizedPoint = normalizedPoint
            self.timestamp = timestamp
        }
    }

    private var lastLetterTap: RecentTap?
    private var pendingCorrection: RecentTap?

    /// Maximum seconds between mistyped letter -> Backspace -> replacement letter.
    public let windowSeconds: TimeInterval
    /// Gentle learning rate per typo correction.
    public let learningRate: Double

    public init(windowSeconds: TimeInterval = 2.0, learningRate: Double = 0.18) {
        self.windowSeconds = windowSeconds
        self.learningRate = learningRate
    }

    public mutating func recordBackspace(at timestamp: TimeInterval = Date().timeIntervalSince1970) {
        guard let last = lastLetterTap, timestamp - last.timestamp <= windowSeconds else {
            pendingCorrection = nil
            lastLetterTap = nil
            return
        }
        pendingCorrection = last
        lastLetterTap = nil
    }

    public mutating func reset() {
        lastLetterTap = nil
        pendingCorrection = nil
    }

    /// Records a letter tap. If it immediately follows a Backspace after a neighboring key,
    /// nudges `letter`'s adaptation in `profile` toward the earlier tap coordinate and returns true.
    @discardableResult
    public mutating func recordLetterTap(
        letter: String,
        normalizedPoint: Point2D,
        timestamp: TimeInterval = Date().timeIntervalSince1970,
        profile: inout KeyboardProfile
    ) -> Bool {
        let lower = letter.lowercased()
        defer {
            lastLetterTap = RecentTap(letter: lower, normalizedPoint: normalizedPoint, timestamp: timestamp)
        }

        guard profile.liveTypoLearningEnabled,
              let pending = pendingCorrection,
              timestamp - pending.timestamp <= windowSeconds,
              pending.letter != lower else {
            pendingCorrection = nil
            return false
        }

        pendingCorrection = nil

        // Only adapt when the mistyped key and intended key are neighbors (within ~2 key widths)
        let wrongCenter = AdaptiveLayoutEngine.standardCenter(for: pending.letter, middleRowWidth: profile.middleRowWidth)
        let intendedCenter = AdaptiveLayoutEngine.standardCenter(for: lower, middleRowWidth: profile.middleRowWidth)
        guard wrongCenter.distance(to: intendedCenter) <= 0.42 else {
            return false
        }

        var adaptation = profile.adaptation(for: lower)
        let targetDx = pending.normalizedPoint.x - intendedCenter.x
        let targetDy = pending.normalizedPoint.y - intendedCenter.y

        adaptation.offsetX += (targetDx - adaptation.offsetX) * learningRate
        adaptation.offsetY += (targetDy - adaptation.offsetY) * learningRate
        adaptation.widthScale = min(1.30, adaptation.widthScale + 0.012)

        profile.setAdaptation(adaptation, for: lower)
        profile.typoCorrectionCount += 1
        return true
    }
}
