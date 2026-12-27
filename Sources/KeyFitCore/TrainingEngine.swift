import Foundation

public struct TapSample: Codable, Equatable, Sendable {
    public let letter: String
    /// Normalized [0, 1] x [0, 1] inside the blind tap frame.
    public let point: Point2D

    public init(letter: String, point: Point2D) {
        self.letter = letter.lowercased()
        self.point = point
    }
}

public struct TrainingSession: Equatable, Sendable {
    public static let lines: [String] = [
        "the quick brown fox jumps over the lazy dog",
        "pack my box with five dozen liquor jugs",
        "sphinx of black quartz judge my vow",
        "how vexingly quick daft zebras jump",
        "two driven jocks help fax my big quiz",
    ]

    public private(set) var lineIndex: Int = 0
    public private(set) var characterIndex: Int = 0
    public private(set) var samples: [TapSample] = []
    public private(set) var isCompleted: Bool = false

    public init() {
        skipSpaces()
    }

    public var currentLine: String {
        guard lineIndex < Self.lines.count else { return "" }
        return Self.lines[lineIndex]
    }

    public var totalLines: Int { Self.lines.count }

    public var currentTargetLetter: String? {
        guard !isCompleted, lineIndex < Self.lines.count else { return nil }
        let chars = Array(Self.lines[lineIndex])
        guard characterIndex < chars.count else { return nil }
        return String(chars[characterIndex]).lowercased()
    }

    public var progressFraction: Double {
        let total = Double(Self.lines.count)
        guard !isCompleted else { return 1.0 }
        let lineChars = max(1, currentLine.filter { $0 != " " }.count)
        let typedInLine = currentLine.prefix(characterIndex).filter { $0 != " " }.count
        return (Double(lineIndex) + Double(typedInLine) / Double(lineChars)) / total
    }

    @discardableResult
    public mutating func recordTap(at normalizedPoint: Point2D) -> Bool {
        guard let target = currentTargetLetter else { return false }
        let clamped = Point2D(
            x: min(1.0, max(0.0, normalizedPoint.x)),
            y: min(1.0, max(0.0, normalizedPoint.y))
        )
        samples.append(TapSample(letter: target, point: clamped))
        characterIndex += 1
        advanceIfNeeded()
        return isCompleted
    }

    public mutating func undoLastTap() {
        guard !samples.isEmpty else { return }
        samples.removeLast()
        if isCompleted {
            isCompleted = false
            lineIndex = Self.lines.count - 1
            characterIndex = Self.lines[lineIndex].count - 1
            return
        }
        if characterIndex > 0 {
            characterIndex -= 1
            let chars = Array(Self.lines[lineIndex])
            while characterIndex > 0 && chars[characterIndex] == " " {
                characterIndex -= 1
            }
        } else if lineIndex > 0 {
            lineIndex -= 1
            characterIndex = max(0, Self.lines[lineIndex].count - 1)
        }
    }

    private mutating func advanceIfNeeded() {
        skipSpaces()
        if lineIndex < Self.lines.count && characterIndex >= Self.lines[lineIndex].count {
            lineIndex += 1
            characterIndex = 0
            skipSpaces()
        }
        if lineIndex >= Self.lines.count {
            isCompleted = true
        }
    }

    private mutating func skipSpaces() {
        guard lineIndex < Self.lines.count else { return }
        let chars = Array(Self.lines[lineIndex])
        while characterIndex < chars.count && chars[characterIndex] == " " {
            characterIndex += 1
        }
    }

    /// Computes personalized per-letter adaptations from recorded blind-tap samples.
    public static func computeTrainedAdaptations(
        from samples: [TapSample],
        middleRowWidth: Double = 0.0
    ) -> [String: KeyAdaptation] {
        var grouped: [String: [Point2D]] = [:]
        for sample in samples {
            grouped[sample.letter, default: []].append(sample.point)
        }

        var rawOffsets: [String: Point2D] = [:]
        var widthScales: [String: Double] = [:]

        for letter in AdaptiveLayoutEngine.allLetters {
            guard let pts = grouped[letter], !pts.isEmpty else { continue }
            let std = AdaptiveLayoutEngine.standardCenter(for: letter, middleRowWidth: middleRowWidth)
            let meanX = pts.map(\.x).reduce(0, +) / Double(pts.count)
            let meanY = pts.map(\.y).reduce(0, +) / Double(pts.count)

            // Dampen extreme outliers gently so stray taps never distort the whole row
            let dx = min(0.055, max(-0.055, (meanX - std.x) * 0.72))
            let dy = min(0.060, max(-0.060, (meanY - std.y) * 0.72))
            rawOffsets[letter] = Point2D(x: dx, y: dy)

            // Slightly widen keys with higher tap spread so they are easier to hit
            if pts.count >= 2 {
                let varX = pts.map { pow($0.x - meanX, 2) }.reduce(0, +) / Double(pts.count)
                let spread = varX.squareRoot()
                widthScales[letter] = min(1.18, max(0.92, 0.98 + spread * 2.2))
            } else {
                widthScales[letter] = 1.0
            }
        }

        // Smooth each key slightly with its immediate row neighbors for organic Voronoi flow
        let rows = [AdaptiveLayoutEngine.row0Letters, AdaptiveLayoutEngine.row1Letters, AdaptiveLayoutEngine.row2Letters]
        var adaptations: [String: KeyAdaptation] = [:]

        for row in rows {
            for (i, letter) in row.enumerated() {
                guard let own = rawOffsets[letter] else { continue }
                var sumX = own.x * 0.72
                var sumY = own.y * 0.72
                var wSum = 0.72

                if i > 0, let left = rawOffsets[row[i - 1]] {
                    sumX += left.x * 0.14
                    sumY += left.y * 0.14
                    wSum += 0.14
                }
                if i + 1 < row.count, let right = rawOffsets[row[i + 1]] {
                    sumX += right.x * 0.14
                    sumY += right.y * 0.14
                    wSum += 0.14
                }

                let adaptation = KeyAdaptation(
                    offsetX: sumX / wSum,
                    offsetY: sumY / wSum,
                    widthScale: widthScales[letter] ?? 1.0,
                    heightScale: 1.0
                ).clamped()
                adaptations[letter] = adaptation
            }
        }

        return adaptations
    }
}
