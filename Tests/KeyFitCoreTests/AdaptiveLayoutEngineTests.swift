import XCTest
@testable import KeyFitCore

final class AdaptiveLayoutEngineTests: XCTestCase {

    func testFullKeyboardProducesAllExpectedKeysAndBounds() {
        let profile = KeyboardProfile.defaultProfiles()[0]
        let width = 390.0
        let height = 224.0
        let keys = AdaptiveLayoutEngine.computeFullKeyboard(
            profile: profile,
            layer: .letters,
            shiftState: .off,
            useAdaptive: true,
            includeGlobe: true,
            width: width,
            height: height
        )

        // 10 + 9 + 9 (shift + 7 + backspace) + 4 bottom = 32 keys
        XCTAssertEqual(keys.count, 32)

        let letters = keys.filter(\.isAdaptiveLetter)
        XCTAssertEqual(letters.count, 26)

        for key in keys {
            XCTAssertEqual(key.visualPolygon.vertices.count, 4, "Key \(key.id) should be a quad")
            XCTAssertGreaterThan(key.visualPolygon.area, 10.0, "Key \(key.id) must have positive area")
            let box = key.visualPolygon.boundingBox
            XCTAssertGreaterThanOrEqual(box.minX, -1.0)
            XCTAssertLessThanOrEqual(box.maxX, width + 1.0)
            XCTAssertGreaterThanOrEqual(box.minY, -1.0)
            XCTAssertLessThanOrEqual(box.maxY, height + 1.0)
        }
    }

    func testMinimumWidthAndNonOverlapUnderExtremeAdaptations() {
        var extreme = KeyboardProfile(name: "Extreme", middleRowWidth: 1.0, keySpacing: 0.0)
        for (idx, letter) in AdaptiveLayoutEngine.allLetters.enumerated() {
            extreme.setAdaptation(
                KeyAdaptation(
                    offsetX: idx.isMultiple(of: 2) ? 0.06 : -0.06,
                    offsetY: idx.isMultiple(of: 3) ? 0.07 : -0.07,
                    widthScale: idx.isMultiple(of: 2) ? 1.45 : 0.65,
                    heightScale: idx.isMultiple(of: 2) ? 1.35 : 0.75
                ),
                for: letter
            )
        }

        for middle in [0.0, 0.5, 1.0] {
            for spacing in [0.0, 0.5, 1.0] {
                extreme.middleRowWidth = middle
                extreme.keySpacing = spacing
                let keys = AdaptiveLayoutEngine.computeLetterZone(
                    profile: extreme,
                    useAdaptive: true,
                    width: 390,
                    height: 170
                )

                // Check each row's keys are strictly ordered left-to-right with minimum width
                for row in 0...2 {
                    let rowKeys = keys.filter { $0.row == row }.sorted { $0.column < $1.column }
                    for i in 0..<rowKeys.count {
                        let k = rowKeys[i]
                        let topW = k.cellPolygon.vertices[1].x - k.cellPolygon.vertices[0].x
                        let botW = k.cellPolygon.vertices[2].x - k.cellPolygon.vertices[3].x
                        XCTAssertGreaterThanOrEqual(topW, 0.045, "Row \(row) key \(k.id) top edge collapsed")
                        XCTAssertGreaterThanOrEqual(botW, 0.045, "Row \(row) key \(k.id) bottom edge collapsed")
                        if i + 1 < rowKeys.count {
                            let next = rowKeys[i + 1]
                            XCTAssertLessThan(
                                k.visualPolygon.centroid.x,
                                next.visualPolygon.centroid.x,
                                "Adjacent keys overlapped in row \(row)"
                            )
                            XCTAssertFalse(
                                k.visualPolygon.contains(next.visualPolygon.centroid),
                                "Key \(k.id) contains neighbor \(next.id) centroid"
                            )
                        }
                    }
                }
            }
        }
    }

    func testHitTestingCentroidAndGutterFallback() {
        let profile = KeyboardProfile.defaultProfiles()[0]
        let keys = AdaptiveLayoutEngine.computeFullKeyboard(
            profile: profile,
            width: 390,
            height: 224
        )

        for key in keys {
            let hit = AdaptiveLayoutEngine.hitTest(point: key.labelCenter, in: keys)
            XCTAssertEqual(hit?.id, key.id, "Centroid of \(key.id) should hit itself")
        }

        // Tap directly in the gap between 'q' and 'w' must still resolve to 'q' or 'w'
        guard let q = keys.first(where: { $0.id == "letter_q" }),
              let w = keys.first(where: { $0.id == "letter_w" }) else {
            return XCTFail("Missing q or w")
        }
        let gutterPoint = Point2D(
            x: (q.visualPolygon.boundingBox.maxX + w.visualPolygon.boundingBox.minX) * 0.5,
            y: q.labelCenter.y
        )
        let gutterHit = AdaptiveLayoutEngine.hitTest(point: gutterPoint, in: keys)
        XCTAssertTrue(gutterHit?.id == "letter_q" || gutterHit?.id == "letter_w")
    }

    func testTrainingSessionSkipsSpacesAndComputesAdaptations() {
        var session = TrainingSession()
        XCTAssertEqual(session.currentTargetLetter, "t")
        XCTAssertEqual(session.lineIndex, 0)

        var tapCount = 0
        while !session.isCompleted {
            guard let target = session.currentTargetLetter else { break }
            let std = AdaptiveLayoutEngine.standardCenter(for: target)
            // Simulate a consistent slight downward-right thumb bias
            let biased = Point2D(x: min(1.0, std.x + 0.025), y: min(1.0, std.y + 0.020))
            session.recordTap(at: biased)
            tapCount += 1
        }

        XCTAssertTrue(session.isCompleted)
        XCTAssertGreaterThan(tapCount, 140)

        let adaptations = TrainingSession.computeTrainedAdaptations(from: session.samples)
        XCTAssertEqual(adaptations.count, 26)
        // Center letters should reflect positive X and Y bias
        let fAdapt = adaptations["f"]
        XCTAssertNotNil(fAdapt)
        XCTAssertGreaterThan(fAdapt!.offsetX, 0.005)
        XCTAssertGreaterThan(fAdapt!.offsetY, 0.005)
    }

    func testTypoLearnerNudgesIntendedNeighborKey() {
        var profile = KeyboardProfile(name: "Test", adaptations: [:], trainedAdaptations: [:])
        var learner = TypoLearner(windowSeconds: 2.0, learningRate: 0.25)

        // User meant 'g' (center ~0.45, 0.5), accidentally hit 'f' (center ~0.35, 0.5) at (0.39, 0.52)
        let mistypedTap = Point2D(x: 0.39, y: 0.52)
        let didAdapt1 = learner.recordLetterTap(letter: "f", normalizedPoint: mistypedTap, timestamp: 100.0, profile: &profile)
        XCTAssertFalse(didAdapt1)

        learner.recordBackspace(at: 100.4)

        let intendedTap = Point2D(x: 0.45, y: 0.50)
        let didAdapt2 = learner.recordLetterTap(letter: "g", normalizedPoint: intendedTap, timestamp: 100.7, profile: &profile)
        XCTAssertTrue(didAdapt2)
        XCTAssertEqual(profile.typoCorrectionCount, 1)
        // 'g' should nudge leftward (negative offsetX) toward 0.39
        XCTAssertLessThan(profile.adaptation(for: "g").offsetX, 0.0)

        // Disabled typo learning should not adapt
        profile.liveTypoLearningEnabled = false
        learner.recordBackspace(at: 101.0)
        let didAdapt3 = learner.recordLetterTap(letter: "h", normalizedPoint: Point2D(x: 0.55, y: 0.5), timestamp: 101.3, profile: &profile)
        XCTAssertFalse(didAdapt3)
        XCTAssertEqual(profile.typoCorrectionCount, 1)
    }

    func testStorePersistenceRoundTripAndRestoreTrained() {
        let suite = "co.worldwidewebb.keyfit.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = KeyFitStore(userDefaults: defaults)
        var state = store.load()
        var active = state.activeProfile
        let trained = ["a": KeyAdaptation(offsetX: 0.02, offsetY: -0.01, widthScale: 1.1, heightScale: 1.0)]
        active.trainedAdaptations = trained
        active.adaptations = trained
        active.setAdaptation(KeyAdaptation(offsetX: -0.03, offsetY: 0.03), for: "a")
        active.middleRowWidth = 0.65
        active.keySpacing = 0.8
        state.activeProfile = active
        store.save(state)

        let reloaded = store.load()
        XCTAssertEqual(reloaded.activeProfile.middleRowWidth, 0.65, accuracy: 1e-6)
        XCTAssertEqual(reloaded.activeProfile.keySpacing, 0.8, accuracy: 1e-6)
        XCTAssertEqual(reloaded.activeProfile.adaptation(for: "a").offsetX, -0.03, accuracy: 1e-6)

        var restored = reloaded.activeProfile
        restored.restoreTrainedPositions()
        XCTAssertEqual(restored.adaptation(for: "a").offsetX, 0.02, accuracy: 1e-6)
    }

    func testBottomRowOmitsGlobeWhenSystemProvidesIt() {
        let profile = KeyboardProfile.defaultProfiles()[0]
        let withGlobe = AdaptiveLayoutEngine.computeFullKeyboard(
            profile: profile, includeGlobe: true, width: 390, height: 216
        )
        let withoutGlobe = AdaptiveLayoutEngine.computeFullKeyboard(
            profile: profile, includeGlobe: false, width: 390, height: 216
        )
        XCTAssertTrue(withGlobe.contains { $0.kind == .globe })
        XCTAssertFalse(withoutGlobe.contains { $0.kind == .globe })
        XCTAssertEqual(withoutGlobe.filter { $0.row == 3 }.count, 3)

        let spaceWith = withGlobe.first { $0.kind == .space }!.visualPolygon.boundingBox
        let spaceWithout = withoutGlobe.first { $0.kind == .space }!.visualPolygon.boundingBox
        XCTAssertGreaterThan(spaceWithout.width, spaceWith.width)
    }

    func testNativeGuttersAndEdgeInsets() {
        let profile = KeyboardProfile.defaultProfiles()[0]
        let width = 390.0
        let height = 216.0
        let keys = AdaptiveLayoutEngine.computeFullKeyboard(
            profile: profile, layer: .numbers, includeGlobe: false, width: width, height: height
        )
        let top = keys.filter { $0.row == 0 }.sorted { $0.column < $1.column }
        let second = keys.filter { $0.row == 1 }.sorted { $0.column < $1.column }

        let horizontalGutter = top[1].visualPolygon.boundingBox.minX - top[0].visualPolygon.boundingBox.maxX
        XCTAssertEqual(horizontalGutter, 6.0, accuracy: 1.0)

        let verticalGutter = second[0].visualPolygon.boundingBox.minY - top[0].visualPolygon.boundingBox.maxY
        XCTAssertEqual(verticalGutter, 11.2, accuracy: 1.5)
        XCTAssertGreaterThan(verticalGutter, horizontalGutter)

        let leftInset = top[0].visualPolygon.boundingBox.minX
        let rightInset = width - top[top.count - 1].visualPolygon.boundingBox.maxX
        XCTAssertEqual(leftInset, 3.5, accuracy: 1.0)
        XCTAssertEqual(rightInset, 3.5, accuracy: 1.0)

        let topInset = top[0].visualPolygon.boundingBox.minY
        XCTAssertGreaterThanOrEqual(topInset, 6.0)
        XCTAssertLessThanOrEqual(topInset, 8.5)

        let bottom = keys.filter { $0.row == 3 }
        let bottomInset = height - bottom.map { $0.visualPolygon.boundingBox.maxY }.max()!
        XCTAssertLessThanOrEqual(bottomInset, 6.5)

        // Four rows of equal height.
        let rowHeights = [0, 1, 2, 3].map { r -> Double in
            let box = keys.first { $0.row == r }!.visualPolygon.boundingBox
            return box.maxY - box.minY
        }
        for h in rowHeights {
            XCTAssertEqual(h, rowHeights[0], accuracy: 0.5)
        }
    }
}
