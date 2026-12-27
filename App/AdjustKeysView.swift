import SwiftUI
import KeyFitCore

struct AdjustKeysView: View {
    @EnvironmentObject private var vm: KeyFitViewModel
    @Environment(\.colorScheme) private var colorScheme

    @State private var selectedLetter: String?
    @State private var draggingLetter: String?
    @State private var dragStartAdaptation: KeyAdaptation?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // Header (matches frame_15.png & frame_16.png)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Adjust keys")
                        .font(.system(size: 28, weight: .bold))
                    Text("Drag a letter key to move it. Lift your finger to save.")
                        .font(.system(size: 15))
                        .foregroundStyle(.secondary)
                }
                .padding(.top, 10)

                // Interactive morphed QWERTY preview
                interactiveKeyboardPreview
                    .frame(height: 196)
                    .accessibilityElement(children: .ignore)
                    .accessibilityIdentifier("adjustKeyboard")
                    .padding(10)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(colorScheme == .dark ? Color(white: 0.11) : Color(white: 0.91))
                    )

                // Inline width/height bar when a key is tapped
                if let letter = selectedLetter {
                    selectedKeyBar(letter: letter)
                }

                // Undo / Restore trained positions row
                HStack {
                    Button("Undo") {
                        vm.undo()
                    }
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(vm.canUndo ? Color.primary : Color.secondary.opacity(0.45))
                    .disabled(!vm.canUndo)

                    Spacer()

                    Button("Restore trained positions") {
                        vm.restoreTrainedPositions()
                    }
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.primary)
                }
                .padding(.vertical, 2)

                // Middle row width slider
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Middle row width")
                            .font(.system(size: 15, weight: .semibold))
                        Spacer()
                        Button("Reset") {
                            vm.pushUndoSnapshot()
                            var p = vm.activeProfile
                            p.middleRowWidth = 0.0
                            vm.activeProfile = p
                        }
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.secondary)
                    }

                    Slider(
                        value: Binding(
                            get: { vm.activeProfile.middleRowWidth },
                            set: { newVal in
                                var p = vm.activeProfile
                                p.middleRowWidth = newVal
                                vm.activeProfile = p
                            }
                        ),
                        in: 0.0...1.0
                    )
                    .tint(.primary)

                    HStack {
                        Text("Centered")
                        Spacer()
                        Text("Full width")
                    }
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)

                    Text("Adjacent keys keep a minimum width as you adjust.")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                        .padding(.top, 2)
                }

                // Key spacing slider
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Key spacing")
                            .font(.system(size: 15, weight: .semibold))
                        Spacer()
                        Button("Reset") {
                            vm.pushUndoSnapshot()
                            var p = vm.activeProfile
                            p.keySpacing = 0.35
                            vm.activeProfile = p
                        }
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.secondary)
                    }

                    Slider(
                        value: Binding(
                            get: { vm.activeProfile.keySpacing },
                            set: { newVal in
                                var p = vm.activeProfile
                                p.keySpacing = newVal
                                vm.activeProfile = p
                            }
                        ),
                        in: 0.0...1.0
                    )
                    .tint(.primary)

                    HStack {
                        Text("Narrow")
                        Spacer()
                        Text("Wide")
                    }
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                }

                Text("Tap a key to adjust its width and height.")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .padding(.top, 4)
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 28)
        }
        .background(colorScheme == .dark ? Color.black : Color.white)
        #if DEBUG
        .onAppear { DemoPlayback.ready.insert("adjust") }
        .onReceive(NotificationCenter.default.publisher(for: .keyfitDemoAdjust)) { note in
            if let letter = note.userInfo?["select"] as? String {
                selectedLetter = letter
                return
            }
            guard let letter = note.userInfo?["letter"] as? String,
                  let dx = note.userInfo?["dx"] as? Double,
                  let dy = note.userInfo?["dy"] as? Double else { return }
            let begin = note.userInfo?["begin"] as? Bool ?? false
            if begin {
                vm.pushUndoSnapshot()
                dragStartAdaptation = vm.activeProfile.adaptation(for: letter)
                draggingLetter = letter
            }
            guard let base = dragStartAdaptation else { return }
            var updated = base
            updated.offsetX = base.offsetX + dx
            updated.offsetY = base.offsetY + dy
            var profile = vm.activeProfile
            profile.setAdaptation(updated, for: letter)
            vm.activeProfile = profile
            if abs(dx) > 0.001 || abs(dy) > 0.001 {
                draggingLetter = letter
            }
        }
        #endif
    }

    private var interactiveKeyboardPreview: some View {
        GeometryReader { geo in
            let keys = AdaptiveLayoutEngine.computeLetterZone(
                profile: vm.activeProfile,
                useAdaptive: true,
                width: Double(geo.size.width),
                height: Double(geo.size.height)
            )
            ZStack {
                ForEach(keys) { key in
                    let letter: String? = {
                        if case .character(let ch) = key.kind { return ch }
                        return nil
                    }()
                    let isSelected = (letter != nil && letter == selectedLetter)
                    let isDragging = (letter != nil && letter == draggingLetter)
                    let pts = key.visualPolygon.vertices.map { CGPoint(x: $0.x, y: $0.y) }

                    RoundedPolygonShape(vertices: pts, cornerRadius: 7)
                        .fill(
                            isSelected || isDragging
                                ? Color.primary
                                : (colorScheme == .dark ? Color(white: 0.18) : Color.white)
                        )
                        .shadow(color: .black.opacity(colorScheme == .dark ? 0.0 : 0.10), radius: 1.5, y: 1)
                        .overlay(
                            RoundedPolygonShape(vertices: pts, cornerRadius: 7)
                                .stroke(Color.primary.opacity(colorScheme == .dark ? 0.18 : 0.07), lineWidth: 0.75)
                        )

                    keyCaption(key, highlighted: isSelected || isDragging)
                        .position(x: key.labelCenter.x, y: key.labelCenter.y)
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let startPt = Point2D(x: Double(value.startLocation.x), y: Double(value.startLocation.y))
                        if draggingLetter == nil {
                            guard let hit = AdaptiveLayoutEngine.hitTest(point: startPt, in: keys),
                                  case .character(let ch) = hit.kind else { return }
                            draggingLetter = ch
                            dragStartAdaptation = vm.activeProfile.adaptation(for: ch)
                            vm.pushUndoSnapshot()
                        }
                        guard let ch = draggingLetter,
                              let base = dragStartAdaptation,
                              geo.size.width > 0, geo.size.height > 0 else { return }
                        let dist = hypot(value.translation.width, value.translation.height)
                        if dist > 4 {
                            let dx = Double(value.translation.width / geo.size.width)
                            let dy = Double(value.translation.height / geo.size.height)
                            var updated = base
                            updated.offsetX = base.offsetX + dx
                            updated.offsetY = base.offsetY + dy
                            var profile = vm.activeProfile
                            profile.setAdaptation(updated, for: ch)
                            vm.activeProfile = profile
                        }
                    }
                    .onEnded { value in
                        let dist = hypot(value.translation.width, value.translation.height)
                        if dist <= 4, let ch = draggingLetter {
                            // Treat as a tap -> toggle width/height editor for this key
                            selectedLetter = (selectedLetter == ch) ? nil : ch
                        }
                        draggingLetter = nil
                        dragStartAdaptation = nil
                    }
            )
        }
    }

    private func selectedKeyBar(letter: String) -> some View {
        let adapt = vm.activeProfile.adaptation(for: letter)
        return VStack(spacing: 10) {
            HStack {
                Text("Key “\(letter)”")
                    .font(.system(size: 14, weight: .semibold))
                Spacer()
                Button("Reset key") {
                    vm.pushUndoSnapshot()
                    var p = vm.activeProfile
                    p.setAdaptation(.identity, for: letter)
                    vm.activeProfile = p
                }
                .font(.system(size: 13))
                .foregroundStyle(.secondary)

                Button {
                    selectedLetter = nil
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 12) {
                Text("Width")
                    .font(.system(size: 13))
                    .frame(width: 48, alignment: .leading)
                Slider(
                    value: Binding(
                        get: { adapt.widthScale },
                        set: { v in
                            var a = vm.activeProfile.adaptation(for: letter)
                            a.widthScale = v
                            var p = vm.activeProfile
                            p.setAdaptation(a, for: letter)
                            vm.activeProfile = p
                        }
                    ),
                    in: 0.65...1.45
                )
                .tint(.primary)
            }

            HStack(spacing: 12) {
                Text("Height")
                    .font(.system(size: 13))
                    .frame(width: 48, alignment: .leading)
                Slider(
                    value: Binding(
                        get: { adapt.heightScale },
                        set: { v in
                            var a = vm.activeProfile.adaptation(for: letter)
                            a.heightScale = v
                            var p = vm.activeProfile
                            p.setAdaptation(a, for: letter)
                            vm.activeProfile = p
                        }
                    ),
                    in: 0.75...1.35
                )
                .tint(.primary)
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.045))
        )
    }

    @ViewBuilder
    private func keyCaption(_ key: ComputedKey, highlighted: Bool) -> some View {
        let fg: Color = highlighted ? (colorScheme == .dark ? .black : .white) : .primary
        switch key.kind {
        case .shift:
            Image(systemName: "shift")
                .font(.system(size: 13))
                .foregroundStyle(fg)
        case .backspace:
            Image(systemName: "delete.left")
                .font(.system(size: 13))
                .foregroundStyle(fg)
        default:
            Text(key.label)
                .font(.system(size: 15, weight: highlighted ? .semibold : .regular))
                .foregroundStyle(fg)
        }
    }
}
