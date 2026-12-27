import Foundation

public enum KeyboardLayer: String, Codable, Equatable, Sendable {
    case letters
    case numbers
    case symbols
}

public enum ShiftState: String, Codable, Equatable, Sendable {
    case off
    case shifted
    case capsLock
}

public enum KeyKind: Equatable, Hashable, Sendable {
    case character(String)
    case shift
    case backspace
    case modeNumbers
    case modeLetters
    case modeSymbols
    case space
    case returnKey
    case globe
}

public struct KeyAdaptation: Codable, Equatable, Hashable, Sendable {
    public var offsetX: Double
    public var offsetY: Double
    public var widthScale: Double
    public var heightScale: Double

    public static let identity = KeyAdaptation(offsetX: 0, offsetY: 0, widthScale: 1.0, heightScale: 1.0)

    public init(offsetX: Double = 0, offsetY: Double = 0, widthScale: Double = 1.0, heightScale: Double = 1.0) {
        self.offsetX = offsetX
        self.offsetY = offsetY
        self.widthScale = widthScale
        self.heightScale = heightScale
    }

    public func clamped() -> KeyAdaptation {
        KeyAdaptation(
            offsetX: min(0.06, max(-0.06, offsetX)),
            offsetY: min(0.07, max(-0.07, offsetY)),
            widthScale: min(1.45, max(0.65, widthScale)),
            heightScale: min(1.35, max(0.75, heightScale))
        )
    }
}

public struct KeyboardProfile: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var isBuiltIn: Bool
    public var adaptations: [String: KeyAdaptation]
    public var trainedAdaptations: [String: KeyAdaptation]
    /// 0.0 = centered (classic iOS inset), 1.0 = full width
    public var middleRowWidth: Double
    /// 0.0 = narrow gap, 1.0 = wide gap
    public var keySpacing: Double
    public var liveTypoLearningEnabled: Bool
    public var typoCorrectionCount: Int
    public var hasCompletedTraining: Bool

    public init(
        id: UUID = UUID(),
        name: String,
        isBuiltIn: Bool = false,
        adaptations: [String: KeyAdaptation] = [:],
        trainedAdaptations: [String: KeyAdaptation] = [:],
        middleRowWidth: Double = 0.0,
        keySpacing: Double = 0.35,
        liveTypoLearningEnabled: Bool = true,
        typoCorrectionCount: Int = 0,
        hasCompletedTraining: Bool = false
    ) {
        self.id = id
        self.name = name
        self.isBuiltIn = isBuiltIn
        self.adaptations = adaptations
        self.trainedAdaptations = trainedAdaptations
        self.middleRowWidth = min(1.0, max(0.0, middleRowWidth))
        self.keySpacing = min(1.0, max(0.0, keySpacing))
        self.liveTypoLearningEnabled = liveTypoLearningEnabled
        self.typoCorrectionCount = typoCorrectionCount
        self.hasCompletedTraining = hasCompletedTraining
    }

    public func adaptation(for letter: String) -> KeyAdaptation {
        adaptations[letter.lowercased()] ?? .identity
    }

    public mutating func setAdaptation(_ adaptation: KeyAdaptation, for letter: String) {
        adaptations[letter.lowercased()] = adaptation.clamped()
    }

    public mutating func restoreTrainedPositions() {
        adaptations = trainedAdaptations
    }

    public static func defaultProfiles() -> [KeyboardProfile] {
        let twoHandedId = UUID(uuidString: "A0100000-0000-0000-0000-000000000001")!
        let leftThumbId = UUID(uuidString: "A0100000-0000-0000-0000-000000000002")!
        let rightThumbId = UUID(uuidString: "A0100000-0000-0000-0000-000000000003")!

        // Subtle ergonomic thumb arc starting points for one-handed presets
        let leftThumbAdaptations: [String: KeyAdaptation] = [
            "q": KeyAdaptation(offsetX: 0.008, offsetY: 0.010, widthScale: 1.05, heightScale: 1.02),
            "w": KeyAdaptation(offsetX: 0.010, offsetY: 0.006, widthScale: 1.04, heightScale: 1.0),
            "e": KeyAdaptation(offsetX: 0.012, offsetY: -0.006, widthScale: 1.05, heightScale: 1.0),
            "r": KeyAdaptation(offsetX: 0.010, offsetY: -0.012, widthScale: 1.02, heightScale: 1.02),
            "t": KeyAdaptation(offsetX: 0.005, offsetY: -0.015, widthScale: 1.02, heightScale: 1.04),
            "y": KeyAdaptation(offsetX: -0.010, offsetY: -0.008, widthScale: 0.96, heightScale: 1.0),
            "u": KeyAdaptation(offsetX: -0.014, offsetY: 0.004, widthScale: 0.95, heightScale: 1.0),
            "i": KeyAdaptation(offsetX: -0.016, offsetY: 0.012, widthScale: 0.94, heightScale: 1.0),
            "o": KeyAdaptation(offsetX: -0.018, offsetY: 0.018, widthScale: 0.92, heightScale: 1.0),
            "p": KeyAdaptation(offsetX: -0.020, offsetY: 0.022, widthScale: 0.92, heightScale: 1.0),
            "a": KeyAdaptation(offsetX: 0.008, offsetY: 0.008, widthScale: 1.06, heightScale: 1.02),
            "s": KeyAdaptation(offsetX: 0.010, offsetY: 0.002, widthScale: 1.05, heightScale: 1.0),
            "d": KeyAdaptation(offsetX: 0.010, offsetY: -0.008, widthScale: 1.04, heightScale: 1.02),
            "f": KeyAdaptation(offsetX: 0.006, offsetY: -0.010, widthScale: 1.03, heightScale: 1.02),
            "g": KeyAdaptation(offsetX: -0.004, offsetY: -0.006, widthScale: 0.98, heightScale: 1.0),
            "h": KeyAdaptation(offsetX: -0.012, offsetY: 0.004, widthScale: 0.95, heightScale: 1.0),
            "j": KeyAdaptation(offsetX: -0.014, offsetY: 0.012, widthScale: 0.94, heightScale: 1.0),
            "k": KeyAdaptation(offsetX: -0.016, offsetY: 0.016, widthScale: 0.93, heightScale: 1.0),
            "l": KeyAdaptation(offsetX: -0.018, offsetY: 0.020, widthScale: 0.92, heightScale: 1.0),
        ]

        let rightThumbAdaptations: [String: KeyAdaptation] = [
            "q": KeyAdaptation(offsetX: 0.020, offsetY: 0.022, widthScale: 0.92, heightScale: 1.0),
            "w": KeyAdaptation(offsetX: 0.018, offsetY: 0.018, widthScale: 0.92, heightScale: 1.0),
            "e": KeyAdaptation(offsetX: 0.016, offsetY: 0.012, widthScale: 0.94, heightScale: 1.0),
            "r": KeyAdaptation(offsetX: 0.014, offsetY: 0.004, widthScale: 0.95, heightScale: 1.0),
            "t": KeyAdaptation(offsetX: 0.010, offsetY: -0.008, widthScale: 0.96, heightScale: 1.0),
            "y": KeyAdaptation(offsetX: -0.005, offsetY: -0.015, widthScale: 1.02, heightScale: 1.04),
            "u": KeyAdaptation(offsetX: -0.010, offsetY: -0.012, widthScale: 1.02, heightScale: 1.02),
            "i": KeyAdaptation(offsetX: -0.012, offsetY: -0.006, widthScale: 1.05, heightScale: 1.0),
            "o": KeyAdaptation(offsetX: -0.010, offsetY: 0.006, widthScale: 1.04, heightScale: 1.0),
            "p": KeyAdaptation(offsetX: -0.008, offsetY: 0.010, widthScale: 1.05, heightScale: 1.02),
            "a": KeyAdaptation(offsetX: 0.018, offsetY: 0.020, widthScale: 0.92, heightScale: 1.0),
            "s": KeyAdaptation(offsetX: 0.016, offsetY: 0.016, widthScale: 0.93, heightScale: 1.0),
            "d": KeyAdaptation(offsetX: 0.014, offsetY: 0.012, widthScale: 0.94, heightScale: 1.0),
            "f": KeyAdaptation(offsetX: 0.012, offsetY: 0.004, widthScale: 0.95, heightScale: 1.0),
            "g": KeyAdaptation(offsetX: 0.004, offsetY: -0.006, widthScale: 0.98, heightScale: 1.0),
            "h": KeyAdaptation(offsetX: -0.006, offsetY: -0.010, widthScale: 1.03, heightScale: 1.02),
            "j": KeyAdaptation(offsetX: -0.010, offsetY: -0.008, widthScale: 1.04, heightScale: 1.02),
            "k": KeyAdaptation(offsetX: -0.010, offsetY: 0.002, widthScale: 1.05, heightScale: 1.0),
            "l": KeyAdaptation(offsetX: -0.008, offsetY: 0.008, widthScale: 1.06, heightScale: 1.02),
        ]

        // Give Two-Handed a subtle, immediately visible ergonomic curve so first launch feels alive,
        // while keeping standard QWERTY toggleable for comparison.
        let twoHandedStarter: [String: KeyAdaptation] = [
            "w": KeyAdaptation(offsetX: 0.004, offsetY: 0.006, widthScale: 1.04, heightScale: 1.0),
            "e": KeyAdaptation(offsetX: 0.008, offsetY: 0.014, widthScale: 1.08, heightScale: 1.02),
            "r": KeyAdaptation(offsetX: 0.004, offsetY: 0.018, widthScale: 1.04, heightScale: 1.04),
            "t": KeyAdaptation(offsetX: 0.002, offsetY: 0.024, widthScale: 1.06, heightScale: 1.08),
            "y": KeyAdaptation(offsetX: -0.006, offsetY: 0.026, widthScale: 0.94, heightScale: 1.06),
            "u": KeyAdaptation(offsetX: -0.008, offsetY: 0.028, widthScale: 0.92, heightScale: 1.04),
            "i": KeyAdaptation(offsetX: -0.004, offsetY: 0.020, widthScale: 1.05, heightScale: 1.02),
            "o": KeyAdaptation(offsetX: -0.002, offsetY: 0.010, widthScale: 1.06, heightScale: 1.0),
            "d": KeyAdaptation(offsetX: 0.006, offsetY: 0.012, widthScale: 1.05, heightScale: 1.0),
            "f": KeyAdaptation(offsetX: 0.004, offsetY: 0.018, widthScale: 1.04, heightScale: 1.02),
            "g": KeyAdaptation(offsetX: 0.000, offsetY: 0.022, widthScale: 1.00, heightScale: 1.04),
            "h": KeyAdaptation(offsetX: -0.006, offsetY: 0.024, widthScale: 0.96, heightScale: 1.04),
            "j": KeyAdaptation(offsetX: -0.008, offsetY: 0.022, widthScale: 0.94, heightScale: 1.02),
            "k": KeyAdaptation(offsetX: -0.004, offsetY: 0.012, widthScale: 1.02, heightScale: 1.0),
            "l": KeyAdaptation(offsetX: 0.002, offsetY: 0.002, widthScale: 1.08, heightScale: 1.0),
            "x": KeyAdaptation(offsetX: 0.005, offsetY: 0.008, widthScale: 1.04, heightScale: 1.0),
            "c": KeyAdaptation(offsetX: 0.004, offsetY: 0.012, widthScale: 1.04, heightScale: 1.0),
            "v": KeyAdaptation(offsetX: 0.000, offsetY: 0.014, widthScale: 1.00, heightScale: 1.0),
            "b": KeyAdaptation(offsetX: -0.004, offsetY: 0.014, widthScale: 0.98, heightScale: 1.0),
            "n": KeyAdaptation(offsetX: -0.004, offsetY: 0.010, widthScale: 1.00, heightScale: 1.0),
            "m": KeyAdaptation(offsetX: 0.002, offsetY: 0.004, widthScale: 1.08, heightScale: 1.0),
        ]

        return [
            KeyboardProfile(
                id: twoHandedId,
                name: "Two-Handed",
                isBuiltIn: true,
                adaptations: twoHandedStarter,
                trainedAdaptations: twoHandedStarter,
                middleRowWidth: 0.0,
                keySpacing: 0.35
            ),
            KeyboardProfile(
                id: leftThumbId,
                name: "Left Thumb",
                isBuiltIn: true,
                adaptations: leftThumbAdaptations,
                trainedAdaptations: leftThumbAdaptations,
                middleRowWidth: 0.25,
                keySpacing: 0.35
            ),
            KeyboardProfile(
                id: rightThumbId,
                name: "Right Thumb",
                isBuiltIn: true,
                adaptations: rightThumbAdaptations,
                trainedAdaptations: rightThumbAdaptations,
                middleRowWidth: 0.25,
                keySpacing: 0.35
            ),
        ]
    }
}

public struct KeyFitState: Codable, Equatable, Sendable {
    public var profiles: [KeyboardProfile]
    public var activeProfileID: UUID
    public var useAdaptiveLayout: Bool
    public var hapticsEnabled: Bool

    public init(
        profiles: [KeyboardProfile] = KeyboardProfile.defaultProfiles(),
        activeProfileID: UUID? = nil,
        useAdaptiveLayout: Bool = true,
        hapticsEnabled: Bool = true
    ) {
        let resolvedProfiles = profiles.isEmpty ? KeyboardProfile.defaultProfiles() : profiles
        self.profiles = resolvedProfiles
        if let active = activeProfileID, resolvedProfiles.contains(where: { $0.id == active }) {
            self.activeProfileID = active
        } else {
            self.activeProfileID = resolvedProfiles[0].id
        }
        self.useAdaptiveLayout = useAdaptiveLayout
        self.hapticsEnabled = hapticsEnabled
    }

    public var activeProfile: KeyboardProfile {
        get {
            profiles.first(where: { $0.id == activeProfileID }) ?? profiles[0]
        }
        set {
            if let idx = profiles.firstIndex(where: { $0.id == newValue.id }) {
                profiles[idx] = newValue
            } else {
                profiles.append(newValue)
            }
            activeProfileID = newValue.id
        }
    }
}
