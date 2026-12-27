import SwiftUI
import KeyFitCore

private struct RippleDot: Identifiable {
    let id = UUID()
    let point: CGPoint
    var expanded: Bool = false
}

struct TrainingView: View {
    @EnvironmentObject private var vm: KeyFitViewModel
    @Environment(\.colorScheme) private var colorScheme
    var onFinishGoToAdjust: () -> Void

    @State private var session = TrainingSession()
    @State private var ripples: [RippleDot] = []
    @State private var showHelp: Bool = false
    @State private var morphProgress: Double = 0.0
    @State private var trainedPreviewProfile: KeyboardProfile?
    @State private var demoFrameSize: CGSize = .zero

    var body: some View {
        VStack(spacing: 0) {
            // Header: centered logo + ? button (matches frame_12.png)
            ZStack {
                KeyFitLogoMark(size: 22)
                HStack {
                    if !session.samples.isEmpty && !session.isCompleted {
                        Button("Reset") {
                            resetSession()
                        }
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        showHelp = true
                    } label: {
                        Image(systemName: "questionmark.circle")
                            .font(.system(size: 20, weight: .regular))
                            .foregroundStyle(.primary)
                            .frame(width: 44, height: 44)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)

            if session.isCompleted, let preview = trainedPreviewProfile {
                completionMorphView(profile: preview)
            } else {
                activeTrainingView
            }
        }
        .background(colorScheme == .dark ? Color.black : Color.white)
        #if DEBUG
        .onAppear {
            NotificationCenter.default.post(name: .keyfitDemoReady, object: "training")
            DemoPlayback.ready.insert("training")
        }
        #endif
        .alert("Keyboard training", isPresented: $showHelp) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Tap inside the blank frame where your thumbs naturally expect each highlighted letter. KeyFit builds a custom key map from your taps.")
        }
    }

    private var activeTrainingView: some View {
        VStack(spacing: 0) {
            // Title + 1 / 5 counter
            HStack {
                Text("Keyboard training")
                    .font(.system(size: 16, weight: .semibold))
                Spacer()
                Text("\(min(session.lineIndex + 1, session.totalLines)) / \(session.totalLines)")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)

            // 5-segment progress bar
            HStack(spacing: 6) {
                ForEach(0..<session.totalLines, id: \.self) { idx in
                    Capsule()
                        .fill(idx <= session.lineIndex ? Color.primary : Color.primary.opacity(0.14))
                        .frame(height: 3)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)

            // Mini QWERTY guide with current letter highlighted
            MiniQWERTYGuide(activeLetter: session.currentTargetLetter)
                .padding(.horizontal, 16)
                .padding(.top, 16)

            // Monospace pangram line with solid block highlight on current letter
            highlightedPangramText
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.top, 18)

            // Sub-instruction (matches frame_12.png verbatim)
            Text("Tap inside the frame where you expect the highlighted key to be. Skip spaces.")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.top, 8)

            Spacer(minLength: 12)

            // Blind tap frame matching keyboard height
            VStack(spacing: 8) {
                GeometryReader { geo in
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(colorScheme == .dark ? Color(white: 0.12) : Color(white: 0.89))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(Color.primary.opacity(0.65), lineWidth: 1.0)
                            )

                        Text("Type here")
                            .font(.system(size: 13, weight: .regular))
                            .foregroundStyle(.secondary.opacity(0.75))

                        // Concentric tap ripples
                        ForEach(ripples) { ripple in
                            ZStack {
                                Circle()
                                    .stroke(Color.primary.opacity(ripple.expanded ? 0.18 : 0.55), lineWidth: 1.0)
                                    .frame(width: ripple.expanded ? 34 : 18, height: ripple.expanded ? 34 : 18)
                                Circle()
                                    .stroke(Color.primary.opacity(0.45), lineWidth: 1.0)
                                    .frame(width: 18, height: 18)
                                Circle()
                                    .fill(Color.primary.opacity(0.85))
                                    .frame(width: 10, height: 10)
                            }
                            .position(ripple.point)
                            .allowsHitTesting(false)
                        }

                        // Corner Shift & Backspace keys (matches frame_12.png)
                        VStack {
                            Spacer()
                            HStack {
                                keyCapStub(systemName: "shift")
                                Spacer()
                                Button {
                                    session.undoLastTap()
                                    if !ripples.isEmpty { ripples.removeLast() }
                                } label: {
                                    keyCapStub(systemName: "delete.left")
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(6)
                        }
                    }
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onEnded { value in
                                let pt = value.location
                                guard geo.size.width > 0, geo.size.height > 0 else { return }
                                let norm = Point2D(
                                    x: Double(pt.x / geo.size.width),
                                    y: Double(pt.y / geo.size.height)
                                )
                                handleBlindTap(point: pt, normalized: norm)
                            }
                    )
                }
                .frame(height: 172)
                .padding(.horizontal, 8)
                .accessibilityElement(children: .ignore)
                .accessibilityIdentifier("blindTapFrame")
                .background(
                    GeometryReader { proxy in
                        Color.clear
                            .onAppear { demoFrameSize = proxy.size }
                            .onChange(of: proxy.size) { _, size in demoFrameSize = size }
                    }
                )
                #if DEBUG
                .onReceive(NotificationCenter.default.publisher(for: .keyfitDemoTrainingTap)) { note in
                    guard let letter = note.userInfo?["letter"] as? String else { return }
                    let index = note.userInfo?["index"] as? Int ?? 0
                    let size = demoFrameSize
                    guard size.width > 1, size.height > 1 else { return }
                    let center = demoStandardCenter(letter)
                    let offset = demoFingerOffset(letter: letter, index: index)
                    let nx = min(0.96, max(0.04, center.x + offset.x))
                    let ny = min(0.94, max(0.06, center.y + offset.y))
                    let point = CGPoint(x: nx * size.width, y: ny * size.height)
                    handleBlindTap(point: point, normalized: Point2D(x: nx, y: ny))
                }
                #endif

                // Decorative standard bottom row matching keyboard proportions
                HStack(spacing: 6) {
                    bottomBarStub(label: "123", width: 68)
                    bottomBarStub(label: "Space", width: nil)
                    bottomBarStub(systemName: "return", width: 76)
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 10)
            }
            .padding(.top, 10)
            .background(colorScheme == .dark ? Color(white: 0.06) : Color(white: 0.93))
        }
    }

    private func completionMorphView(profile: KeyboardProfile) -> some View {
        VStack(spacing: 20) {
            Spacer()

            VStack(spacing: 6) {
                Text("Layout trained")
                    .font(.system(size: 24, weight: .bold))
                Text("Saved to \(vm.activeProfile.name)")
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
            }

            // Animated morph from standard QWERTY -> trained custom polygons
            MorphKeyboardPreview(profile: profile, progress: morphProgress)
                .frame(height: 186)
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(colorScheme == .dark ? Color(white: 0.09) : Color(white: 0.92))
                )
                .padding(.horizontal, 16)

            HStack(spacing: 12) {
                Button {
                    resetSession()
                } label: {
                    Text("Train again")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.primary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.25), lineWidth: 1)
                        )
                }

                Button {
                    onFinishGoToAdjust()
                } label: {
                    Text("Adjust keys")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(colorScheme == .dark ? .black : .white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color.primary)
                        )
                }
            }
            .padding(.horizontal, 16)

            Spacer()
        }
        .onAppear {
            morphProgress = 0.0
            withAnimation(.spring(response: 0.85, dampingFraction: 0.78).delay(0.2)) {
                morphProgress = 1.0
            }
        }
    }

    private var highlightedPangramText: some View {
        let chars = Array(session.currentLine)
        let idx = session.characterIndex
        var attributed = AttributedString()

        for (i, ch) in chars.enumerated() {
            var part = AttributedString(String(ch))
            part.font = .system(size: 17, weight: i == idx ? .semibold : .regular, design: .monospaced)
            if i == idx {
                part.backgroundColor = colorScheme == .dark ? .white : .black
                part.foregroundColor = colorScheme == .dark ? .black : .white
            } else if i < idx {
                part.foregroundColor = .primary.opacity(0.35)
            } else {
                part.foregroundColor = .primary.opacity(0.85)
            }
            attributed.append(part)
        }
        return Text(attributed)
            .lineSpacing(4)
    }

    private func handleBlindTap(point: CGPoint, normalized: Point2D) {
        if vm.state.hapticsEnabled {
            UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.5)
        }

        let newRipple = RippleDot(point: point)
        ripples.append(newRipple)
        if ripples.count > 6 {
            ripples.removeFirst()
        }
        let id = newRipple.id
        withAnimation(.easeOut(duration: 0.25)) {
            if let rIdx = ripples.firstIndex(where: { $0.id == id }) {
                ripples[rIdx].expanded = true
            }
        }

        let finished = session.recordTap(at: normalized)
        if finished {
            let trained = TrainingSession.computeTrainedAdaptations(
                from: session.samples,
                middleRowWidth: vm.activeProfile.middleRowWidth
            )
            vm.applyTrainedAdaptations(trained)
            trainedPreviewProfile = vm.activeProfile
        }
    }

    private func resetSession() {
        session = TrainingSession()
        ripples.removeAll()
        trainedPreviewProfile = nil
        morphProgress = 0.0
    }

    private func keyCapStub(systemName: String) -> some View {
        Image(systemName: systemName)
            .font(.system(size: 15, weight: .regular))
            .foregroundStyle(.primary)
            .frame(width: 42, height: 42)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(colorScheme == .dark ? Color(white: 0.20) : Color.white)
                    .shadow(color: .black.opacity(0.08), radius: 1, y: 1)
            )
    }

    private func bottomBarStub(label: String? = nil, systemName: String? = nil, width: CGFloat?) -> some View {
        Group {
            if let label {
                Text(label)
                    .font(.system(size: 14, weight: .regular))
            } else if let systemName {
                Image(systemName: systemName)
                    .font(.system(size: 15, weight: .regular))
            }
        }
        .foregroundStyle(.primary)
        .frame(maxWidth: width == nil ? .infinity : width, minHeight: 42, maxHeight: 42)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(colorScheme == .dark ? Color(white: 0.18) : Color.white)
                .shadow(color: .black.opacity(0.08), radius: 1, y: 1)
        )
    }
}

private struct MiniQWERTYGuide: View {
    let activeLetter: String?
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 5) {
            rowView(AdaptiveLayoutEngine.row0Letters)
            rowView(AdaptiveLayoutEngine.row1Letters)
                .padding(.horizontal, 14)
            HStack(spacing: 4) {
                miniIconCap("shift")
                ForEach(AdaptiveLayoutEngine.row2Letters, id: \.self) { ch in
                    miniKeyCap(ch)
                }
                miniIconCap("delete.left")
            }
        }
    }

    private func rowView(_ letters: [String]) -> some View {
        HStack(spacing: 4) {
            ForEach(letters, id: \.self) { ch in
                miniKeyCap(ch)
            }
        }
    }

    private func miniKeyCap(_ ch: String) -> some View {
        let isActive = (ch == activeLetter)
        return Text(ch)
            .font(.system(size: 13, weight: isActive ? .semibold : .regular))
            .foregroundStyle(isActive ? (colorScheme == .dark ? .black : .white) : .primary)
            .frame(maxWidth: .infinity, minHeight: 28, maxHeight: 28)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(isActive ? Color.primary : (colorScheme == .dark ? Color.white.opacity(0.11) : Color.black.opacity(0.06)))
            )
    }

    private func miniIconCap(_ systemName: String) -> some View {
        Image(systemName: systemName)
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .frame(width: 34, height: 28)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.045))
            )
    }
}

private struct MorphKeyboardPreview: View {
    let profile: KeyboardProfile
    let progress: Double
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        GeometryReader { geo in
            let interpolated = interpolatedProfile(progress: progress)
            let keys = AdaptiveLayoutEngine.computeLetterZone(
                profile: interpolated,
                useAdaptive: true,
                width: Double(geo.size.width),
                height: Double(geo.size.height)
            )
            ZStack {
                ForEach(keys) { key in
                    let pts = key.visualPolygon.vertices.map { CGPoint(x: $0.x, y: $0.y) }
                    RoundedPolygonShape(vertices: pts, cornerRadius: 7)
                        .fill(colorScheme == .dark ? Color(white: 0.16) : Color.white)
                        .overlay(
                            RoundedPolygonShape(vertices: pts, cornerRadius: 7)
                                .stroke(Color.primary.opacity(colorScheme == .dark ? 0.18 : 0.08), lineWidth: 0.75)
                        )

                    keyLabel(key)
                        .position(x: key.labelCenter.x, y: key.labelCenter.y)
                }
            }
        }
    }

    private func interpolatedProfile(progress t: Double) -> KeyboardProfile {
        var copy = profile
        var blended: [String: KeyAdaptation] = [:]
        for letter in AdaptiveLayoutEngine.allLetters {
            let a = profile.adaptation(for: letter)
            blended[letter] = KeyAdaptation(
                offsetX: a.offsetX * t,
                offsetY: a.offsetY * t,
                widthScale: 1.0 + (a.widthScale - 1.0) * t,
                heightScale: 1.0 + (a.heightScale - 1.0) * t
            )
        }
        copy.adaptations = blended
        return copy
    }

    @ViewBuilder
    private func keyLabel(_ key: ComputedKey) -> some View {
        switch key.kind {
        case .shift:
            Image(systemName: "shift").font(.system(size: 13))
        case .backspace:
            Image(systemName: "delete.left").font(.system(size: 13))
        default:
            Text(key.label).font(.system(size: 15, weight: .regular))
        }
    }
}


#if DEBUG
private func demoStandardCenter(_ letter: String) -> (x: Double, y: Double) {
    let row0 = Array("qwertyuiop").map(String.init)
    let row1 = Array("asdfghjkl").map(String.init)
    let row2 = Array("zxcvbnm").map(String.init)
    if let idx = row0.firstIndex(of: letter) {
        return ((Double(idx) + 0.5) / 10.0, 1.0 / 6.0)
    }
    if let idx = row1.firstIndex(of: letter) {
        let inset = 0.05
        let span = 1.0 - 2.0 * inset
        return (inset + ((Double(idx) + 0.5) / 9.0) * span, 0.5)
    }
    if let idx = row2.firstIndex(of: letter) {
        return (0.135 + ((Double(idx) + 0.5) / 7.0) * (0.865 - 0.135), 5.0 / 6.0)
    }
    return (0.5, 0.5)
}

private func demoFingerOffset(letter: String, index: Int) -> (x: Double, y: Double) {
    let left = Set(Array("qwertasdfgzxcv").map(String.init))
    let side = left.contains(letter) ? -1.0 : 1.0
    let jitterX = sin(Double(index) * 1.7) * 0.012
    let jitterY = cos(Double(index) * 1.3) * 0.010
    return (side * 0.028 + jitterX, 0.022 + jitterY)
}
#endif
