import UIKit
import CoreText
import KeyFitCore

public protocol AdaptiveKeyboardDelegate: AnyObject {
    func keyboardDidInsertText(_ text: String)
    func keyboardDidDeleteBackward()
    func keyboardDidPressReturn()
    func keyboardDidRequestNextKeyboard()
    func keyboardDidUpdateProfile(_ profile: KeyboardProfile)
}

/// High-performance UIKit renderer & multi-touch hit-tester for KeyFit's rounded-polygon keys.
/// Shared verbatim between the real iOS Keyboard Extension and the companion app's live playground.
public final class AdaptiveKeyboardUIView: UIView {
    public weak var delegate: AdaptiveKeyboardDelegate?

    public var profile: KeyboardProfile {
        didSet {
            if oldValue != profile {
                recomputeKeys()
            }
        }
    }

    public var useAdaptive: Bool = true {
        didSet {
            if oldValue != useAdaptive {
                recomputeKeys()
            }
        }
    }

    public var includeGlobe: Bool = false {
        didSet {
            if oldValue != includeGlobe {
                recomputeKeys()
            }
        }
    }

    public var hapticsEnabled: Bool = true

    public private(set) var layerMode: KeyboardLayer = .letters {
        didSet { recomputeKeys() }
    }

    public private(set) var shiftState: ShiftState = .off {
        didSet { recomputeKeys() }
    }

    private var computedKeys: [ComputedKey] = []
    private var pressedKeyIDs: Set<String> = []
    private var activeTouches: [UITouch: String] = [:]
    private var lastShiftTapTime: TimeInterval = 0
    private var lastSpaceTapTime: TimeInterval = 0
    private var backspaceTimer: Timer?
    private var backspaceRepeatCount: Int = 0
    private var typoLearner = TypoLearner()
    private let haptic = UIImpactFeedbackGenerator(style: .light)

    public init(profile: KeyboardProfile) {
        self.profile = profile
        super.init(frame: .zero)
        isMultipleTouchEnabled = true
        isOpaque = false
        contentMode = .redraw
        backgroundColor = .clear
        isAccessibilityElement = true
        accessibilityIdentifier = "adaptiveKeyboard"
        accessibilityLabel = "Adaptive keyboard"
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (self: Self, _) in
            self.setNeedsDisplay()
        }
        #if DEBUG
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleDemoKey(_:)),
            name: Notification.Name("keyfit.demo.key"),
            object: nil
        )
        #endif
    }

    #if DEBUG
    @objc private func handleDemoKey(_ note: Notification) {
        guard window != nil, let token = note.object as? String else { return }
        let key: ComputedKey?
        switch token {
        case "shift":
            key = computedKeys.first { $0.kind == .shift }
        case "backspace":
            key = computedKeys.first { $0.kind == .backspace }
        case "space":
            key = computedKeys.first { $0.kind == .space }
        case "mode":
            key = computedKeys.first { $0.kind == .modeNumbers || ($0.kind == .modeLetters && layerMode == .letters) }
        case "symbols":
            key = computedKeys.first { $0.kind == .modeSymbols }
        case "letters":
            key = computedKeys.first { $0.kind == .modeLetters }
        default:
            key = computedKeys.first {
                if case .character(let ch) = $0.kind { return ch.lowercased() == token.lowercased() }
                return $0.label.lowercased() == token.lowercased()
            }
        }
        guard let key else { return }
        pressedKeyIDs.insert(key.id)
        setNeedsDisplay()
        let loc = CGPoint(x: key.labelCenter.x, y: key.labelCenter.y)
        if key.kind == .backspace {
            handleBackspaceTrigger()
        } else {
            handleKeyDown(key, at: loc)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.09) { [weak self] in
            self?.pressedKeyIDs.remove(key.id)
            self?.setNeedsDisplay()
        }
    }

    #endif

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        backspaceTimer?.invalidate()
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        recomputeKeys()
        #if DEBUG
        if window != nil {
            NotificationCenter.default.post(name: Notification.Name("keyfit.demo.ready"), object: "keyboard")
        }
        #endif
    }

    public func recomputeKeys() {
        guard bounds.width > 20, bounds.height > 20 else { return }
        computedKeys = AdaptiveLayoutEngine.computeFullKeyboard(
            profile: profile,
            layer: layerMode,
            shiftState: shiftState,
            useAdaptive: useAdaptive,
            includeGlobe: includeGlobe,
            width: Double(bounds.width),
            height: Double(bounds.height),
            horizontalPadding: AdaptiveLayoutEngine.sideInset,
            topPadding: AdaptiveLayoutEngine.topInset,
            bottomPadding: AdaptiveLayoutEngine.bottomInset
        )
        setNeedsDisplay()
    }

    // MARK: - Drawing

    /// Return key appearance, driven by the host field's `returnKeyType`.
    public enum ReturnKeyStyle: Equatable, Sendable {
        case standard   // "return"
        case next
        case send
        case search
        case go
        case done
        case join
        case route
        case emergencyCall
        case continueAction

        public init(_ type: UIReturnKeyType) {
            switch type {
            case .go: self = .go
            case .google, .yahoo, .search: self = .search
            case .send: self = .send
            case .done: self = .done
            case .next: self = .next
            case .join: self = .join
            case .route: self = .route
            case .emergencyCall: self = .emergencyCall
            case .`continue`: self = .continueAction
            default: self = .standard
            }
        }

        var label: String {
            switch self {
            case .standard: return "return"
            case .next: return "next"
            case .send: return "send"
            case .search: return "search"
            case .go: return "go"
            case .done: return "done"
            case .join: return "join"
            case .route: return "route"
            case .emergencyCall: return "emergency"
            case .continueAction: return "continue"
            }
        }

        /// Native iOS tints the action return keys blue.
        var isProminent: Bool {
            switch self {
            case .send, .search, .go, .done, .join, .route, .continueAction: return true
            case .standard, .next, .emergencyCall: return false
            }
        }
    }

    public var returnKeyStyle: ReturnKeyStyle = .standard {
        didSet {
            if oldValue != returnKeyStyle { setNeedsDisplay() }
        }
    }

    private static let accentBlue = UIColor(red: 0.039, green: 0.518, blue: 1.0, alpha: 1.0) // #0A84FF

    private struct KeyPalette {
        let character: UIColor
        let characterPressed: UIColor
        let functional: UIColor
        let functionalPressed: UIColor
        let shiftActive: UIColor
        let shadow: UIColor
        let label: UIColor
        let labelOnLight: UIColor
    }

    private func palette(isDark: Bool) -> KeyPalette {
        if isDark {
            return KeyPalette(
                character: UIColor(red: 0.263, green: 0.263, blue: 0.275, alpha: 1.0),        // #434346
                characterPressed: UIColor(red: 0.420, green: 0.420, blue: 0.439, alpha: 1.0), // #6B6B70
                functional: UIColor(red: 0.149, green: 0.149, blue: 0.161, alpha: 1.0),       // #262629
                functionalPressed: UIColor(red: 0.263, green: 0.263, blue: 0.275, alpha: 1.0),
                shiftActive: UIColor(white: 0.92, alpha: 1.0),
                shadow: UIColor(white: 0.0, alpha: 0.45),
                label: UIColor(white: 1.0, alpha: 1.0),
                labelOnLight: UIColor(white: 0.0, alpha: 1.0)
            )
        }
        return KeyPalette(
            character: .white,
            characterPressed: UIColor(red: 0.675, green: 0.702, blue: 0.745, alpha: 1.0),     // #ACB3BE
            functional: UIColor(red: 0.675, green: 0.702, blue: 0.745, alpha: 1.0),          // #ACB3BE
            functionalPressed: .white,
            shiftActive: .white,
            shadow: UIColor(white: 0.0, alpha: 0.22),
            label: UIColor(white: 0.0, alpha: 1.0),
            labelOnLight: UIColor(white: 0.0, alpha: 1.0)
        )
    }

    public override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let isDark = traitCollection.userInterfaceStyle == .dark
        let colors = palette(isDark: isDark)

        // Transparent: the system keyboard sheet (rounded, translucent) shows through.
        ctx.clear(rect)

        // Native iOS key corners are ~5–6 pt on modern iPhones.
        let cornerRadius: CGFloat = min(6.0, max(5.0, bounds.height * 0.026))

        for key in computedKeys {
            let isPressed = pressedKeyIDs.contains(key.id)
            let isSpecial = isSpecialKey(key.kind)
            let isShiftActive = (key.kind == .shift && shiftState != .off)
            let isProminentReturn = key.kind == .returnKey && returnKeyStyle.isProminent

            let cgPoints = key.visualPolygon.vertices.map { CGPoint(x: $0.x, y: $0.y) }
            let path = Self.roundedPolygonPath(points: cgPoints, cornerRadius: cornerRadius)

            let fill: UIColor
            var labelColor = colors.label
            if isProminentReturn {
                fill = isPressed ? Self.accentBlue.withAlphaComponent(0.75) : Self.accentBlue
                labelColor = .white
            } else if isShiftActive {
                fill = isPressed ? colors.characterPressed : colors.shiftActive
                labelColor = isDark && !isPressed ? colors.labelOnLight : colors.label
            } else if isSpecial {
                fill = isPressed ? colors.functionalPressed : colors.functional
            } else {
                fill = isPressed ? colors.characterPressed : colors.character
            }

            ctx.saveGState()
            // Subtle 1 pt bottom shadow, no wireframe border.
            ctx.setShadow(offset: CGSize(width: 0, height: 1.0), blur: 0.5, color: colors.shadow.cgColor)
            ctx.addPath(path)
            ctx.setFillColor(fill.cgColor)
            ctx.fillPath()
            ctx.restoreGState()

            drawContent(for: key, color: labelColor, in: ctx)
        }
    }

    private func drawContent(for key: ComputedKey, color: UIColor, in ctx: CGContext) {
        let center = CGPoint(x: key.labelCenter.x, y: key.labelCenter.y)
        let symbolName: String?
        switch key.kind {
        case .shift:
            switch shiftState {
            case .off: symbolName = "shift"
            case .shifted: symbolName = "shift.fill"
            case .capsLock: symbolName = "capslock.fill"
            }
        case .backspace:
            symbolName = "delete.left"
        case .globe:
            symbolName = "globe"
        default:
            symbolName = nil
        }

        if let symbolName {
            let pointSize: CGFloat = min(21, max(16, bounds.height * 0.085))
            let cfg = UIImage.SymbolConfiguration(pointSize: pointSize, weight: .regular)
            if let img = UIImage(systemName: symbolName, withConfiguration: cfg)?.withTintColor(color, renderingMode: .alwaysOriginal) {
                let sz = img.size
                // SF Symbol images carry padding; center on the image box, which is optically centred.
                let drawRect = CGRect(x: center.x - sz.width * 0.5, y: center.y - sz.height * 0.5, width: sz.width, height: sz.height)
                img.draw(in: drawRect)
            }
            return
        }

        let text: String
        let fontSize: CGFloat
        let weight: UIFont.Weight
        switch key.kind {
        case .returnKey:
            text = returnKeyStyle.label
            fontSize = min(16.5, max(14.0, bounds.height * 0.072))
            weight = .regular
        case .space, .modeNumbers, .modeLetters, .modeSymbols:
            text = key.label
            fontSize = min(16.0, max(13.0, bounds.height * 0.068))
            weight = .regular
        case .character(let ch) where Self.smallPunctuation.contains(ch):
            // Baseline punctuation (. , ' ") is tiny at letter size; draw it larger so it reads clearly.
            text = key.label
            fontSize = min(30.0, max(22.0, bounds.height * 0.125))
            weight = .regular
        default:
            text = key.label
            fontSize = min(25.0, max(18.0, bounds.height * 0.105))
            weight = .regular
        }

        Self.drawOpticallyCentered(text, font: UIFont.systemFont(ofSize: fontSize, weight: weight), color: color, at: center)
    }

    private static let smallPunctuation: Set<String> = [".", ",", "'", "\"", "\u{2019}", "\u{201C}", "\u{201D}"]

    /// Draws the text so its ink (glyph) bounds are centred on the given point, instead of centring the
    /// font's line box, which leaves ".", "," low and "'" high.
    static func drawOpticallyCentered(_ text: String, font: UIFont, color: UIColor, at center: CGPoint) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color,
        ]
        let attributed = NSAttributedString(string: text, attributes: attrs)
        let line = CTLineCreateWithAttributedString(attributed)
        // Glyph-path bounds relative to the baseline origin (y up).
        let ink = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        guard ink.width > 0, ink.height > 0 else {
            (text as NSString).draw(at: center, withAttributes: attrs)
            return
        }
        // draw(at:) puts the top of the line box at the given point; the baseline sits ascender below it.
        let baselineY = center.y + ink.midY
        let originX = center.x - ink.midX
        let topY = baselineY - font.ascender
        (text as NSString).draw(at: CGPoint(x: originX, y: topY), withAttributes: attrs)
    }

    private func isSpecialKey(_ kind: KeyKind) -> Bool {
        switch kind {
        case .character, .space: return false
        default: return true
        }
    }

    public static func roundedPolygonPath(points: [CGPoint], cornerRadius: CGFloat) -> CGPath {
        let path = CGMutablePath()
        let count = points.count
        guard count >= 3 else { return path }

        for i in 0..<count {
            let prev = points[(i + count - 1) % count]
            let curr = points[i]
            let next = points[(i + 1) % count]

            let v1 = CGVector(dx: prev.x - curr.x, dy: prev.y - curr.y)
            let v2 = CGVector(dx: next.x - curr.x, dy: next.y - curr.y)
            let len1 = hypot(v1.dx, v1.dy)
            let len2 = hypot(v2.dx, v2.dy)
            let r = min(cornerRadius, len1 * 0.42, len2 * 0.42)

            let p1 = CGPoint(x: curr.x + (v1.dx / max(1e-4, len1)) * r, y: curr.y + (v1.dy / max(1e-4, len1)) * r)
            let p2 = CGPoint(x: curr.x + (v2.dx / max(1e-4, len2)) * r, y: curr.y + (v2.dy / max(1e-4, len2)) * r)

            if i == 0 {
                path.move(to: p1)
            } else {
                path.addLine(to: p1)
            }
            path.addQuadCurve(to: p2, control: curr)
        }
        path.closeSubpath()
        return path
    }

    // MARK: - Touch Handling

    public override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        if hapticsEnabled {
            haptic.prepare()
        }
        for touch in touches {
            let loc = touch.location(in: self)
            guard let key = AdaptiveLayoutEngine.hitTest(point: Point2D(x: Double(loc.x), y: Double(loc.y)), in: computedKeys) else {
                continue
            }
            activeTouches[touch] = key.id
            pressedKeyIDs.insert(key.id)

            if hapticsEnabled {
                haptic.impactOccurred(intensity: 0.55)
            }

            if key.kind == .backspace {
                handleBackspaceTrigger()
                startBackspaceRepeat()
            } else {
                handleKeyDown(key, at: loc)
            }
        }
        setNeedsDisplay()
    }

    public override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            if let keyID = activeTouches.removeValue(forKey: touch) {
                pressedKeyIDs.remove(keyID)
                if keyID.contains("backspace") {
                    stopBackspaceRepeat()
                }
            }
        }
        setNeedsDisplay()
    }

    public override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        touchesEnded(touches, with: event)
    }

    private func handleKeyDown(_ key: ComputedKey, at location: CGPoint) {
        let now = Date().timeIntervalSince1970

        switch key.kind {
        case .character(let ch):
            let out = (layerMode == .letters && shiftState != .off) ? ch.uppercased() : ch
            delegate?.keyboardDidInsertText(out)

            if layerMode == .letters && key.isAdaptiveLetter {
                let side = AdaptiveLayoutEngine.sideInset
                let top = AdaptiveLayoutEngine.topInset
                let innerW = max(1, Double(bounds.width) - 2 * side)
                let innerH = max(1, Double(bounds.height) - top - AdaptiveLayoutEngine.bottomInset)
                let topH = max(1, innerH * AdaptiveLayoutEngine.topZoneFraction)
                let norm = Point2D(
                    x: min(1, max(0, (Double(location.x) - side) / innerW)),
                    y: min(1, max(0, (Double(location.y) - top) / topH))
                )
                var updated = profile
                if typoLearner.recordLetterTap(letter: ch, normalizedPoint: norm, timestamp: now, profile: &updated) {
                    profile = updated
                    delegate?.keyboardDidUpdateProfile(updated)
                }
            }

            if shiftState == .shifted {
                shiftState = .off
            }

        case .shift:
            if now - lastShiftTapTime < 0.35 && shiftState == .shifted {
                shiftState = .capsLock
            } else {
                shiftState = (shiftState == .off) ? .shifted : .off
            }
            lastShiftTapTime = now

        case .modeNumbers:
            layerMode = .numbers

        case .modeSymbols:
            layerMode = .symbols

        case .modeLetters:
            layerMode = .letters

        case .space:
            typoLearner.reset()
            if now - lastSpaceTapTime < 0.32 {
                // Double-tap space inserts period + space
                delegate?.keyboardDidDeleteBackward()
                delegate?.keyboardDidInsertText(". ")
                lastSpaceTapTime = 0
                if layerMode == .letters && shiftState == .off {
                    shiftState = .shifted
                }
            } else {
                delegate?.keyboardDidInsertText(" ")
                lastSpaceTapTime = now
            }

        case .returnKey:
            typoLearner.reset()
            delegate?.keyboardDidPressReturn()

        case .globe:
            delegate?.keyboardDidRequestNextKeyboard()

        case .backspace:
            break
        }
    }

    private func handleBackspaceTrigger() {
        typoLearner.recordBackspace()
        delegate?.keyboardDidDeleteBackward()
    }

    private func startBackspaceRepeat() {
        stopBackspaceRepeat()
        backspaceRepeatCount = 0
        backspaceTimer = Timer.scheduledTimer(withTimeInterval: 0.42, repeats: false) { [weak self] _ in
            self?.backspaceTimer = Timer.scheduledTimer(withTimeInterval: 0.085, repeats: true) { [weak self] _ in
                guard let self else { return }
                self.backspaceRepeatCount += 1
                self.delegate?.keyboardDidDeleteBackward()
            }
        }
    }

    private func stopBackspaceRepeat() {
        backspaceTimer?.invalidate()
        backspaceTimer = nil
        backspaceRepeatCount = 0
    }
}
