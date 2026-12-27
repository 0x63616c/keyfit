import UIKit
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
            horizontalPadding: 4.0,
            verticalPadding: 4.0
        )
        setNeedsDisplay()
    }

    // MARK: - Drawing

    public override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let isDark = traitCollection.userInterfaceStyle == .dark

        // Monochromatic background matching reference frames
        let bgColor = isDark
            ? UIColor(red: 0.0, green: 0.0, blue: 0.0, alpha: 1.0)
            : UIColor(red: 0.925, green: 0.929, blue: 0.937, alpha: 1.0)
        bgColor.setFill()
        ctx.fill(rect)

        let cornerRadius: CGFloat = min(9.5, max(5.5, bounds.height * 0.038))

        for key in computedKeys {
            let isPressed = pressedKeyIDs.contains(key.id)
            let isSpecial = isSpecialKey(key.kind)
            let isShiftActive = (key.kind == .shift && shiftState != .off)

            let cgPoints = key.visualPolygon.vertices.map { CGPoint(x: $0.x, y: $0.y) }
            let path = Self.roundedPolygonPath(points: cgPoints, cornerRadius: cornerRadius)

            ctx.saveGState()

            if isDark {
                // Dark mode: #1C1C1E charcoal keys with crisp subtle 1px top/edge highlight bezel;
                // solid light fill + black text when pressed (matches frame_18.png).
                let fillColor: UIColor
                if isPressed || isShiftActive {
                    fillColor = UIColor(white: 0.88, alpha: 1.0)
                } else if isSpecial {
                    fillColor = UIColor(white: 0.14, alpha: 1.0)
                } else {
                    fillColor = UIColor(white: 0.125, alpha: 1.0)
                }
                ctx.addPath(path)
                ctx.setFillColor(fillColor.cgColor)
                ctx.fillPath()

                // Subtle top-to-bottom sheen on unpressed dark keys
                if !isPressed && !isShiftActive {
                    ctx.saveGState()
                    ctx.addPath(path)
                    ctx.clip()
                    let box = path.boundingBox
                    let colors = [
                        UIColor(white: 1.0, alpha: 0.06).cgColor,
                        UIColor(white: 0.0, alpha: 0.08).cgColor,
                    ] as CFArray
                    if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
                        ctx.drawLinearGradient(
                            grad,
                            start: CGPoint(x: box.midX, y: box.minY),
                            end: CGPoint(x: box.midX, y: box.maxY),
                            options: []
                        )
                    }
                    ctx.restoreGState()
                }

                // Crisp 1px bezel highlight
                ctx.addPath(path)
                let strokeAlpha: CGFloat = (isPressed || isShiftActive) ? 0.35 : 0.16
                ctx.setStrokeColor(UIColor(white: 1.0, alpha: strokeAlpha).cgColor)
                ctx.setLineWidth(1.0 / max(1.0, traitCollection.displayScale) * 1.5)
                ctx.strokePath()
            } else {
                // Light mode: crisp white keys with subtle drop shadow (matches frame_09 & frame_16).
                let fillColor: UIColor
                if isPressed || isShiftActive {
                    fillColor = UIColor(white: 0.82, alpha: 1.0)
                } else if isSpecial {
                    fillColor = UIColor(white: 0.96, alpha: 1.0)
                } else {
                    fillColor = UIColor.white
                }

                ctx.setShadow(
                    offset: CGSize(width: 0, height: 1.0),
                    blur: 1.5,
                    color: UIColor(white: 0.0, alpha: 0.16).cgColor
                )
                ctx.addPath(path)
                ctx.setFillColor(fillColor.cgColor)
                ctx.fillPath()
                ctx.setShadow(offset: .zero, blur: 0, color: nil)

                ctx.addPath(path)
                ctx.setStrokeColor(UIColor(white: 0.0, alpha: 0.06).cgColor)
                ctx.setLineWidth(0.5)
                ctx.strokePath()
            }

            ctx.restoreGState()

            // Key label / SF Symbol
            let textColor: UIColor
            if isDark {
                textColor = (isPressed || isShiftActive) ? .black : UIColor(white: 0.95, alpha: 1.0)
            } else {
                textColor = UIColor(white: 0.08, alpha: 1.0)
            }

            drawContent(for: key, color: textColor, in: ctx)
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
        case .returnKey:
            symbolName = "return"
        case .globe:
            symbolName = "globe"
        default:
            symbolName = nil
        }

        if let symbolName {
            let pointSize: CGFloat = min(20, max(15, bounds.height * 0.075))
            let cfg = UIImage.SymbolConfiguration(pointSize: pointSize, weight: .regular)
            if let img = UIImage(systemName: symbolName, withConfiguration: cfg)?.withTintColor(color, renderingMode: .alwaysOriginal) {
                let sz = img.size
                let drawRect = CGRect(x: center.x - sz.width * 0.5, y: center.y - sz.height * 0.5, width: sz.width, height: sz.height)
                img.draw(in: drawRect)
            }
            return
        }

        let fontSize: CGFloat
        let weight: UIFont.Weight
        switch key.kind {
        case .space, .modeNumbers, .modeLetters, .modeSymbols:
            fontSize = min(15.5, max(12.5, bounds.height * 0.062))
            weight = .regular
        default:
            fontSize = min(22.0, max(16.0, bounds.height * 0.095))
            weight = .regular
        }

        let attrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: fontSize, weight: weight),
            .foregroundColor: color,
        ]
        let nsStr = key.label as NSString
        let size = nsStr.size(withAttributes: attrs)
        let drawPoint = CGPoint(x: center.x - size.width * 0.5, y: center.y - size.height * 0.5)
        nsStr.draw(at: drawPoint, withAttributes: attrs)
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
                let innerW = max(1, Double(bounds.width) - 8.0)
                let topH = max(1, (Double(bounds.height) - 8.0) * 0.76)
                let norm = Point2D(
                    x: min(1, max(0, (Double(location.x) - 4.0) / innerW)),
                    y: min(1, max(0, (Double(location.y) - 4.0) / topH))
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
