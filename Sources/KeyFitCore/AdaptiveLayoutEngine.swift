import Foundation

public struct ComputedKey: Equatable, Identifiable, Sendable {
    public let id: String
    public let label: String
    public let kind: KeyKind
    public let row: Int
    public let column: Int
    /// Normalized [0, 1] x [0, 1] polygon BEFORE spacing inset (touches neighbors cleanly).
    public let cellPolygon: Polygon2D
    /// Pixel-space polygon AFTER spacing inset, ready to render with rounded corners.
    public let visualPolygon: Polygon2D
    /// Pixel-space center for label placement.
    public let labelCenter: Point2D
    /// Whether this key is one of the 26 adaptive QWERTY letters.
    public let isAdaptiveLetter: Bool

    public init(
        id: String,
        label: String,
        kind: KeyKind,
        row: Int,
        column: Int,
        cellPolygon: Polygon2D,
        visualPolygon: Polygon2D,
        labelCenter: Point2D,
        isAdaptiveLetter: Bool
    ) {
        self.id = id
        self.label = label
        self.kind = kind
        self.row = row
        self.column = column
        self.cellPolygon = cellPolygon
        self.visualPolygon = visualPolygon
        self.labelCenter = labelCenter
        self.isAdaptiveLetter = isAdaptiveLetter
    }
}

public enum AdaptiveLayoutEngine {
    public static let row0Letters: [String] = ["q", "w", "e", "r", "t", "y", "u", "i", "o", "p"]
    public static let row1Letters: [String] = ["a", "s", "d", "f", "g", "h", "j", "k", "l"]
    public static let row2Letters: [String] = ["z", "x", "c", "v", "b", "n", "m"]
    public static let allLetters: [String] = row0Letters + row1Letters + row2Letters

    public static let numbersRow0: [String] = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"]
    public static let numbersRow1: [String] = ["-", "/", ":", ";", "(", ")", "$", "&", "@", "\""]
    public static let numbersRow2: [String] = [".", ",", "?", "!", "'"]

    public static let symbolsRow0: [String] = ["[", "]", "{", "}", "#", "%", "^", "*", "+", "="]
    public static let symbolsRow1: [String] = ["_", "\\", "|", "~", "<", ">", "€", "£", "¥", "•"]
    public static let symbolsRow2: [String] = [".", ",", "?", "!", "'"]

    /// Normalized [0, 1] x [0, 1] standard center of each letter inside the 3-row letter zone.
    public static func standardCenter(for letter: String, middleRowWidth: Double = 0.0) -> Point2D {
        let lower = letter.lowercased()
        if let idx = row0Letters.firstIndex(of: lower) {
            let x = (Double(idx) + 0.5) / 10.0
            return Point2D(x: x, y: 1.0 / 6.0)
        }
        if let idx = row1Letters.firstIndex(of: lower) {
            let inset = 0.05 * (1.0 - min(1.0, max(0.0, middleRowWidth)))
            let span = 1.0 - 2.0 * inset
            let x = inset + ((Double(idx) + 0.5) / 9.0) * span
            return Point2D(x: x, y: 0.5)
        }
        if let idx = row2Letters.firstIndex(of: lower) {
            let left = 0.135
            let right = 0.865
            let x = left + ((Double(idx) + 0.5) / 7.0) * (right - left)
            return Point2D(x: x, y: 5.0 / 6.0)
        }
        return Point2D(x: 0.5, y: 0.5)
    }

    public static func rowIndex(for letter: String) -> Int? {
        let lower = letter.lowercased()
        if row0Letters.contains(lower) { return 0 }
        if row1Letters.contains(lower) { return 1 }
        if row2Letters.contains(lower) { return 2 }
        return nil
    }

    /// Computes all keys for a full 4-row keyboard (3 letter/symbol rows + 1 bottom control row)
    /// inside `width x height` points.
    public static func computeFullKeyboard(
        profile: KeyboardProfile,
        layer: KeyboardLayer = .letters,
        shiftState: ShiftState = .off,
        useAdaptive: Bool = true,
        includeGlobe: Bool = false,
        width: Double,
        height: Double,
        horizontalPadding: Double = sideInset,
        topPadding: Double = topInset,
        bottomPadding: Double = bottomInset
    ) -> [ComputedKey] {
        guard width > 20, height > 20 else { return [] }

        let innerW = max(10, width - 2 * horizontalPadding)
        let innerH = max(10, height - topPadding - bottomPadding)
        let topZoneH = innerH * 0.75
        let bottomRowY = topPadding + topZoneH
        let bottomRowH = innerH - topZoneH

        let gaps = insetGaps(for: profile.keySpacing, width: innerW, height: topZoneH)

        var keys: [ComputedKey] = []
        switch layer {
        case .letters:
            let letterKeys = computeLetterZone(
                profile: profile,
                shiftState: shiftState,
                useAdaptive: useAdaptive,
                originX: horizontalPadding,
                originY: topPadding,
                width: innerW,
                height: topZoneH,
                halfGap: gaps.horizontal,
                verticalGap: gaps.vertical
            )
            keys.append(contentsOf: letterKeys)

        case .numbers:
            keys.append(contentsOf: computeGridZone(
                row0: numbersRow0,
                row1: numbersRow1,
                row2: numbersRow2,
                row2Left: (id: "mode_symbols", label: "#+=", kind: .modeSymbols),
                originX: horizontalPadding,
                originY: topPadding,
                width: innerW,
                height: topZoneH,
                halfGap: gaps.horizontal,
                verticalGap: gaps.vertical
            ))

        case .symbols:
            keys.append(contentsOf: computeGridZone(
                row0: symbolsRow0,
                row1: symbolsRow1,
                row2: symbolsRow2,
                row2Left: (id: "mode_numbers", label: "123", kind: .modeNumbers),
                originX: horizontalPadding,
                originY: topPadding,
                width: innerW,
                height: topZoneH,
                halfGap: gaps.horizontal,
                verticalGap: gaps.vertical
            ))
        }

        // Row 3: Bottom control bar (123/ABC, optional Globe, Space, Return)
        let modeKind: KeyKind = (layer == .letters) ? .modeNumbers : .modeLetters
        let modeLabel = (layer == .letters) ? "123" : "ABC"

        var bottomSpecs: [(id: String, label: String, kind: KeyKind, startX: Double, endX: Double)] = []
        if includeGlobe {
            bottomSpecs = [
                ("bottom_mode", modeLabel, modeKind, 0.0, 0.145),
                ("bottom_globe", "globe", .globe, 0.145, 0.265),
                ("bottom_space", "Space", .space, 0.265, 0.775),
                ("bottom_return", "return", .returnKey, 0.775, 1.0),
            ]
        } else {
            bottomSpecs = [
                ("bottom_mode", modeLabel, modeKind, 0.0, 0.20),
                ("bottom_space", "Space", .space, 0.20, 0.775),
                ("bottom_return", "return", .returnKey, 0.775, 1.0),
            ]
        }

        for (col, spec) in bottomSpecs.enumerated() {
            let cell = Polygon2D(vertices: [
                Point2D(x: spec.startX, y: 0.75),
                Point2D(x: spec.endX, y: 0.75),
                Point2D(x: spec.endX, y: 1.0),
                Point2D(x: spec.startX, y: 1.0),
            ])
            let rawPx = Polygon2D(vertices: [
                Point2D(x: horizontalPadding + spec.startX * innerW, y: bottomRowY),
                Point2D(x: horizontalPadding + spec.endX * innerW, y: bottomRowY),
                Point2D(x: horizontalPadding + spec.endX * innerW, y: bottomRowY + bottomRowH),
                Point2D(x: horizontalPadding + spec.startX * innerW, y: bottomRowY + bottomRowH),
            ])
            let vis = rawPx.inset(horizontal: gaps.horizontal, vertical: gaps.vertical)
            keys.append(ComputedKey(
                id: spec.id,
                label: spec.label,
                kind: spec.kind,
                row: 3,
                column: col,
                cellPolygon: cell,
                visualPolygon: vis,
                labelCenter: vis.centroid,
                isAdaptiveLetter: false
            ))
        }

        return keys
    }

    /// Computes ONLY the 3-row QWERTY letter zone (with Shift & Backspace on row 2),
    /// matching the Adjust Keys interactive preview and the top 3 rows of the full keyboard.
    public static func computeLetterZone(
        profile: KeyboardProfile,
        shiftState: ShiftState = .off,
        useAdaptive: Bool = true,
        originX: Double = 0,
        originY: Double = 0,
        width: Double,
        height: Double,
        halfGap: Double? = nil,
        verticalGap: Double? = nil
    ) -> [ComputedKey] {
        guard width > 10, height > 10 else { return [] }
        let computedGaps = insetGaps(for: profile.keySpacing, width: width, height: height)
        let gap = halfGap ?? computedGaps.horizontal
        let vGap = verticalGap ?? (halfGap ?? computedGaps.vertical)

        let middleWidth = useAdaptive ? min(1.0, max(0.0, profile.middleRowWidth)) : 0.0
        let row1Inset = 0.05 * (1.0 - middleWidth)
        let row2LeftEdge = 0.135
        let row2RightEdge = 0.865

        func adapt(_ letter: String) -> KeyAdaptation {
            guard useAdaptive else { return .identity }
            return profile.adaptation(for: letter).clamped()
        }

        // 1. Compute horizontal partitions for each row with strict minimum key width.
        let r0X = partitionRow(
            letters: row0Letters,
            spanStart: 0.0,
            spanEnd: 1.0,
            adapt: adapt,
            minKeyWidth: 0.055
        )
        let r1X = partitionRow(
            letters: row1Letters,
            spanStart: row1Inset,
            spanEnd: 1.0 - row1Inset,
            adapt: adapt,
            minKeyWidth: 0.055
        )
        let r2LetterX = partitionRow(
            letters: row2Letters,
            spanStart: row2LeftEdge,
            spanEnd: row2RightEdge,
            adapt: adapt,
            minKeyWidth: 0.055
        )
        // Row 2 full dividers: [0.0, shift|z, z|x, ..., m|backspace, 1.0]
        var r2X = [0.0]
        r2X.append(contentsOf: r2LetterX)
        r2X.append(1.0)

        // 2. Compute gentle Voronoi-style slant offsets for internal dividers (top vs bottom x)
        let r0Slant = computeSlants(
            dividers: r0X,
            letters: row0Letters,
            adapt: adapt,
            useAdaptive: useAdaptive,
            minKeyWidth: 0.052
        )
        let r1Slant = computeSlants(
            dividers: r1X,
            letters: row1Letters,
            adapt: adapt,
            useAdaptive: useAdaptive,
            minKeyWidth: 0.052
        )
        let r2LetterSlant = computeSlants(
            dividers: r2LetterX,
            letters: row2Letters,
            adapt: adapt,
            useAdaptive: useAdaptive,
            minKeyWidth: 0.052
        )
        var r2TopX = [0.0]
        r2TopX.append(contentsOf: r2LetterSlant.top)
        r2TopX.append(1.0)
        var r2BotX = [0.0]
        r2BotX.append(contentsOf: r2LetterSlant.bottom)
        r2BotX.append(1.0)

        // 3. Smooth inter-row boundary functions y01(x) and y12(x)
        let y01Curve: (Double) -> Double = { x in
            guard useAdaptive else { return 1.0 / 3.0 }
            let base = 1.0 / 3.0
            var delta = 0.0
            var weightSum = 0.25 // gentle baseline pull
            for (i, ch) in row0Letters.enumerated() {
                let cx = (r0X[i] + r0X[i + 1]) * 0.5
                let a = adapt(ch)
                let influence = (a.offsetY * 0.85) + (a.heightScale - 1.0) * 0.09
                let w = exp(-pow((x - cx) / 0.11, 2.0))
                delta += influence * w
                weightSum += w
            }
            for (i, ch) in row1Letters.enumerated() {
                let cx = (r1X[i] + r1X[i + 1]) * 0.5
                let a = adapt(ch)
                let influence = (a.offsetY * 0.65) - (a.heightScale - 1.0) * 0.08
                let w = exp(-pow((x - cx) / 0.11, 2.0))
                delta += influence * w
                weightSum += w
            }
            return min(0.42, max(0.24, base + delta / weightSum))
        }

        let y12Curve: (Double) -> Double = { x in
            guard useAdaptive else { return 2.0 / 3.0 }
            let base = 2.0 / 3.0
            var delta = 0.0
            var weightSum = 0.25
            for (i, ch) in row1Letters.enumerated() {
                let cx = (r1X[i] + r1X[i + 1]) * 0.5
                let a = adapt(ch)
                let influence = (a.offsetY * 0.70) + (a.heightScale - 1.0) * 0.08
                let w = exp(-pow((x - cx) / 0.11, 2.0))
                delta += influence * w
                weightSum += w
            }
            for (i, ch) in row2Letters.enumerated() {
                let cx = (r2LetterX[i] + r2LetterX[i + 1]) * 0.5
                let a = adapt(ch)
                let influence = (a.offsetY * 0.75) - (a.heightScale - 1.0) * 0.09
                let w = exp(-pow((x - cx) / 0.11, 2.0))
                delta += influence * w
                weightSum += w
            }
            let raw = min(0.76, max(0.57, base + delta / weightSum))
            return max(y01Curve(x) + 0.22, raw)
        }

        var result: [ComputedKey] = []
        result.reserveCapacity(28)

        let upper = (shiftState != .off)

        // Row 0: q..p
        for (i, ch) in row0Letters.enumerated() {
            let tlX = r0Slant.top[i]
            let trX = r0Slant.top[i + 1]
            let brX = r0Slant.bottom[i + 1]
            let blX = r0Slant.bottom[i]
            let cell = Polygon2D(vertices: [
                Point2D(x: tlX, y: 0.0),
                Point2D(x: trX, y: 0.0),
                Point2D(x: brX, y: y01Curve(brX)),
                Point2D(x: blX, y: y01Curve(blX)),
            ])
            let vis = cell.scaled(width: width, height: height, offsetX: originX, offsetY: originY).inset(horizontal: gap, vertical: vGap)
            result.append(ComputedKey(
                id: "letter_\(ch)",
                label: upper ? ch.uppercased() : ch,
                kind: .character(ch),
                row: 0,
                column: i,
                cellPolygon: cell,
                visualPolygon: vis,
                labelCenter: vis.centroid,
                isAdaptiveLetter: true
            ))
        }

        // Row 1: a..l
        for (i, ch) in row1Letters.enumerated() {
            let tlX = r1Slant.top[i]
            let trX = r1Slant.top[i + 1]
            let brX = r1Slant.bottom[i + 1]
            let blX = r1Slant.bottom[i]
            let cell = Polygon2D(vertices: [
                Point2D(x: tlX, y: y01Curve(tlX)),
                Point2D(x: trX, y: y01Curve(trX)),
                Point2D(x: brX, y: y12Curve(brX)),
                Point2D(x: blX, y: y12Curve(blX)),
            ])
            let vis = cell.scaled(width: width, height: height, offsetX: originX, offsetY: originY).inset(horizontal: gap, vertical: vGap)
            result.append(ComputedKey(
                id: "letter_\(ch)",
                label: upper ? ch.uppercased() : ch,
                kind: .character(ch),
                row: 1,
                column: i,
                cellPolygon: cell,
                visualPolygon: vis,
                labelCenter: vis.centroid,
                isAdaptiveLetter: true
            ))
        }

        // Row 2: Shift + z..m + Backspace
        let row2Items: [(id: String, label: String, kind: KeyKind, adaptive: Bool)] =
            [("key_shift", "shift", .shift, false)] +
            row2Letters.map { ("letter_\($0)", upper ? $0.uppercased() : $0, .character($0), true) } +
            [("key_backspace", "backspace", .backspace, false)]

        for (i, item) in row2Items.enumerated() {
            let tlX = r2TopX[i]
            let trX = r2TopX[i + 1]
            let brX = r2BotX[i + 1]
            let blX = r2BotX[i]
            let cell = Polygon2D(vertices: [
                Point2D(x: tlX, y: y12Curve(tlX)),
                Point2D(x: trX, y: y12Curve(trX)),
                Point2D(x: brX, y: 1.0),
                Point2D(x: blX, y: 1.0),
            ])
            let vis = cell.scaled(width: width, height: height, offsetX: originX, offsetY: originY).inset(horizontal: gap, vertical: vGap)
            result.append(ComputedKey(
                id: item.id,
                label: item.label,
                kind: item.kind,
                row: 2,
                column: i,
                cellPolygon: cell,
                visualPolygon: vis,
                labelCenter: vis.centroid,
                isAdaptiveLetter: item.adaptive
            ))
        }

        return result
    }

    /// Exact point-in-polygon hit-testing with nearest-key gutter fallback so taps in gaps never drop.
    public static func hitTest(point: Point2D, in keys: [ComputedKey]) -> ComputedKey? {
        guard !keys.isEmpty else { return nil }
        for key in keys {
            if key.visualPolygon.contains(point) {
                return key
            }
        }
        // Fallback: closest polygon edge (gutter recovery)
        var bestKey: ComputedKey?
        var bestDist2 = Double.infinity
        for key in keys {
            let d2 = key.visualPolygon.distanceSquared(to: point)
            if d2 < bestDist2 {
                bestDist2 = d2
                bestKey = key
            }
        }
        return bestKey
    }

    // MARK: - Helpers

    /// Edge insets of the key area inside the keyboard content view (points), matching native iOS.
    public static let sideInset: Double = 0.5
    public static let topInset: Double = 2.0
    public static let bottomInset: Double = 0.0
    /// Fraction of the inner height used by the top three rows (bottom row gets the rest).
    public static let topZoneFraction: Double = 0.75

    /// Half-gutters between keys. Native iOS gutters are ~6 pt horizontal and ~11–12 pt vertical.
    /// The `keySpacing` slider (default 0.35) scales both around those values.
    public static func insetGaps(for keySpacing: Double, width: Double, height: Double) -> (horizontal: Double, vertical: Double) {
        let clamped = min(1.0, max(0.0, keySpacing))
        let scale = max(0.8, min(1.15, min(width / 380.0, height / 160.0)))
        let horizontal = (2.3 + clamped * 2.0) * scale   // default ≈ 3.0 pt -> 6 pt gutter
        let vertical = (4.4 + clamped * 3.4) * scale     // default ≈ 5.6 pt -> 11 pt gutter
        return (max(1.0, horizontal), max(1.5, vertical))
    }

    /// Legacy uniform half-gap (horizontal value).
    public static func insetHalfGap(for keySpacing: Double, width: Double, height: Double) -> Double {
        insetGaps(for: keySpacing, width: width, height: height).horizontal
    }

    private static func computeGridZone(
        row0: [String],
        row1: [String],
        row2: [String],
        row2Left: (id: String, label: String, kind: KeyKind),
        originX: Double,
        originY: Double,
        width: Double,
        height: Double,
        halfGap: Double,
        verticalGap: Double
    ) -> [ComputedKey] {
        var keys: [ComputedKey] = []
        let rowH = 1.0 / 3.0

        func addUniformRow(_ items: [String], row: Int, y0: Double, y1: Double, startX: Double = 0.0, endX: Double = 1.0) {
            let span = endX - startX
            let step = span / Double(items.count)
            for (i, ch) in items.enumerated() {
                let x0 = startX + Double(i) * step
                let x1 = x0 + step
                let cell = Polygon2D(vertices: [
                    Point2D(x: x0, y: y0),
                    Point2D(x: x1, y: y0),
                    Point2D(x: x1, y: y1),
                    Point2D(x: x0, y: y1),
                ])
                let vis = cell.scaled(width: width, height: height, offsetX: originX, offsetY: originY).inset(horizontal: halfGap, vertical: verticalGap)
                keys.append(ComputedKey(
                    id: "sym_\(row)_\(i)_\(ch)",
                    label: ch,
                    kind: .character(ch),
                    row: row,
                    column: i,
                    cellPolygon: cell,
                    visualPolygon: vis,
                    labelCenter: vis.centroid,
                    isAdaptiveLetter: false
                ))
            }
        }

        addUniformRow(row0, row: 0, y0: 0, y1: rowH)
        addUniformRow(row1, row: 1, y0: rowH, y1: rowH * 2)

        // Row 2: left mode key + 5 punctuation keys + backspace
        let leftCell = Polygon2D(vertices: [
            Point2D(x: 0.0, y: rowH * 2),
            Point2D(x: 0.145, y: rowH * 2),
            Point2D(x: 0.145, y: 1.0),
            Point2D(x: 0.0, y: 1.0),
        ])
        let leftVis = leftCell.scaled(width: width, height: height, offsetX: originX, offsetY: originY).inset(horizontal: halfGap, vertical: verticalGap)
        keys.append(ComputedKey(
            id: row2Left.id,
            label: row2Left.label,
            kind: row2Left.kind,
            row: 2,
            column: 0,
            cellPolygon: leftCell,
            visualPolygon: leftVis,
            labelCenter: leftVis.centroid,
            isAdaptiveLetter: false
        ))

        addUniformRow(row2, row: 2, y0: rowH * 2, y1: 1.0, startX: 0.145, endX: 0.855)

        let backCell = Polygon2D(vertices: [
            Point2D(x: 0.855, y: rowH * 2),
            Point2D(x: 1.0, y: rowH * 2),
            Point2D(x: 1.0, y: 1.0),
            Point2D(x: 0.855, y: 1.0),
        ])
        let backVis = backCell.scaled(width: width, height: height, offsetX: originX, offsetY: originY).inset(horizontal: halfGap, vertical: verticalGap)
        keys.append(ComputedKey(
            id: "key_backspace_sym",
            label: "backspace",
            kind: .backspace,
            row: 2,
            column: row2.count + 1,
            cellPolygon: backCell,
            visualPolygon: backVis,
            labelCenter: backVis.centroid,
            isAdaptiveLetter: false
        ))

        return keys
    }

    private static func partitionRow(
        letters: [String],
        spanStart: Double,
        spanEnd: Double,
        adapt: (String) -> KeyAdaptation,
        minKeyWidth: Double
    ) -> [Double] {
        let n = letters.count
        let span = spanEnd - spanStart
        let effectiveMin = min(minKeyWidth, (span / Double(n)) * 0.72)

        // Start from weighted widths
        let weights = letters.map { max(0.55, adapt($0).widthScale) }
        let totalW = weights.reduce(0, +)
        var dividers = [Double](repeating: spanStart, count: n + 1)
        dividers[0] = spanStart
        dividers[n] = spanEnd

        var acc = spanStart
        for i in 0..<(n - 1) {
            acc += (weights[i] / totalW) * span
            dividers[i + 1] = acc
        }

        // Shift dividers toward the midpoint of neighboring keys' offsetX targets
        let baseStep = span / Double(n)
        for i in 0..<(n - 1) {
            let leftCenter = spanStart + (Double(i) + 0.5) * baseStep + adapt(letters[i]).offsetX
            let rightCenter = spanStart + (Double(i) + 1.5) * baseStep + adapt(letters[i + 1]).offsetX
            let midpoint = (leftCenter + rightCenter) * 0.5
            dividers[i + 1] = dividers[i + 1] * 0.45 + midpoint * 0.55
        }

        // Enforce strict minimum key width (forward & backward projection)
        enforceMinimumSpacing(&dividers, start: spanStart, end: spanEnd, minWidth: effectiveMin)
        return dividers
    }

    private static func computeSlants(
        dividers: [Double],
        letters: [String],
        adapt: (String) -> KeyAdaptation,
        useAdaptive: Bool,
        minKeyWidth: Double
    ) -> (top: [Double], bottom: [Double]) {
        guard useAdaptive else { return (dividers, dividers) }
        var top = dividers
        var bottom = dividers
        let n = letters.count
        let span = dividers[n] - dividers[0]
        let effectiveMin = min(minKeyWidth, (span / Double(n)) * 0.70)

        for i in 1..<n {
            let leftA = adapt(letters[i - 1])
            let rightA = adapt(letters[i])
            // Subtle Voronoi tilt from adjacent vertical offset & horizontal pull
            let dy = rightA.offsetY - leftA.offsetY
            let dxAvg = (leftA.offsetX + rightA.offsetX) * 0.5
            let slant = min(0.014, max(-0.014, dy * 0.28 + dxAvg * 0.16))
            top[i] = dividers[i] - slant
            bottom[i] = dividers[i] + slant
        }

        enforceMinimumSpacing(&top, start: dividers[0], end: dividers[n], minWidth: effectiveMin)
        enforceMinimumSpacing(&bottom, start: dividers[0], end: dividers[n], minWidth: effectiveMin)
        return (top, bottom)
    }

    private static func enforceMinimumSpacing(_ d: inout [Double], start: Double, end: Double, minWidth: Double) {
        let n = d.count - 1
        guard n >= 1 else { return }
        d[0] = start
        d[n] = end
        for _ in 0..<4 {
            for i in 1..<n {
                let lo = d[i - 1] + minWidth
                let hi = end - Double(n - i) * minWidth
                d[i] = min(hi, max(lo, d[i]))
            }
            for i in stride(from: n - 1, through: 1, by: -1) {
                let hi = d[i + 1] - minWidth
                let lo = start + Double(i) * minWidth
                d[i] = min(hi, max(lo, d[i]))
            }
        }
    }
}
