import SwiftUI
import Combine
import KeyFitCore

struct HomeView: View {
    @EnvironmentObject private var vm: KeyFitViewModel
    @Environment(\.colorScheme) private var colorScheme
    var onOpenTraining: () -> Void

    @State private var typedText: String = ""
    @State private var showSetupSheet: Bool = false
    @State private var showNewProfileAlert: Bool = false
    @State private var newProfileName: String = ""
    @State private var cursorVisible: Bool = true

    private let cursorTimer = Timer.publish(every: 0.55, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 0) {
            // Top bar
            HStack {
                HStack(spacing: 8) {
                    KeyFitLogoMark(size: 20)
                    Text("KeyFit")
                        .font(.system(size: 18, weight: .semibold))
                }

                Spacer()

                // Profile picker menu
                Menu {
                    ForEach(vm.state.profiles) { profile in
                        Button {
                            vm.selectProfile(profile.id)
                        } label: {
                            HStack {
                                Text(profile.name)
                                if profile.id == vm.activeProfile.id {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }

                    Divider()

                    Button {
                        newProfileName = ""
                        showNewProfileAlert = true
                    } label: {
                        Label("New profile", systemImage: "plus")
                    }

                    if !vm.activeProfile.isBuiltIn {
                        Button(role: .destructive) {
                            vm.deleteProfile(vm.activeProfile.id)
                        } label: {
                            Label("Delete \(vm.activeProfile.name)", systemImage: "trash")
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Text(vm.activeProfile.name)
                            .font(.system(size: 13, weight: .medium))
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(
                        Capsule()
                            .fill(colorScheme == .dark ? Color.white.opacity(0.11) : Color.black.opacity(0.06))
                    )
                }

                Button {
                    showSetupSheet = true
                } label: {
                    Image(systemName: "info.circle")
                        .font(.system(size: 18, weight: .regular))
                        .foregroundStyle(.primary)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Keyboard setup")
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)

            Spacer(minLength: 12)

            // Monochrome typing stage (matches frame_18 / frame_20)
            VStack(spacing: 14) {
                Text("QWERTY")
                    .font(.system(size: 12, weight: .medium))
                    .tracking(1.2)
                    .foregroundStyle(.secondary)

                HStack(spacing: 0) {
                    if typedText.isEmpty {
                        Text("Pizza today?")
                            .font(.system(size: 28, weight: .medium))
                            .foregroundStyle(.secondary.opacity(0.45))
                    } else {
                        Text(typedText)
                            .font(.system(size: 28, weight: .medium))
                            .foregroundStyle(.primary)
                            .lineLimit(2)
                            .multilineTextAlignment(.center)
                    }
                    Rectangle()
                        .fill(Color.primary.opacity(cursorVisible ? 0.9 : 0.0))
                        .frame(width: 2, height: 30)
                        .padding(.leading, 2)
                }
                .frame(minHeight: 48)
                .padding(.horizontal, 24)
                .contentShape(Rectangle())
                .onTapGesture {
                    if !typedText.isEmpty {
                        typedText = ""
                    }
                }

                if !typedText.isEmpty {
                    Button("Clear") {
                        typedText = ""
                    }
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 16)

            // Controls strip: Adapted vs Standard + Typo learning
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    Picker("Layout", selection: Binding(
                        get: { vm.state.useAdaptiveLayout },
                        set: { vm.setUseAdaptive($0) }
                    )) {
                        Text("Adapted").tag(true)
                        Text("Standard").tag(false)
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 210)

                    Spacer()

                    Button {
                        onOpenTraining()
                    } label: {
                        Text(vm.activeProfile.hasCompletedTraining ? "Retrain" : "Train")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(colorScheme == .dark ? .black : .white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(Color.primary))
                    }
                }

                HStack {
                    Toggle(isOn: Binding(
                        get: { vm.activeProfile.liveTypoLearningEnabled },
                        set: { vm.setLiveTypoLearning($0) }
                    )) {
                        HStack(spacing: 6) {
                            Text("Self-adapt on typos")
                                .font(.system(size: 13, weight: .medium))
                            if vm.activeProfile.typoCorrectionCount > 0 {
                                Text("· \(vm.activeProfile.typoCorrectionCount)")
                                    .font(.system(size: 12, weight: .regular))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .toggleStyle(.switch)
                    .tint(.keyFitSwitchTint)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 12)

            // Live adaptive keyboard preview
            AdaptiveKeyboardRepresentable(
                profile: vm.activeProfile,
                useAdaptive: vm.state.useAdaptiveLayout,
                hapticsEnabled: vm.state.hapticsEnabled,
                onInsert: { text in
                    typedText.append(text)
                },
                onDelete: {
                    if !typedText.isEmpty {
                        typedText.removeLast()
                    }
                },
                onReturn: {
                    typedText = ""
                },
                onProfileUpdated: { updated in
                    vm.updateProfileFromKeyboard(updated)
                }
            )
            .frame(height: 236)
        }
        .background(colorScheme == .dark ? Color.black : Color(white: 0.98))
        .onReceive(cursorTimer) { _ in
            cursorVisible.toggle()
        }
        .alert("New profile", isPresented: $showNewProfileAlert) {
            TextField("Profile name", text: $newProfileName)
            Button("Cancel", role: .cancel) {}
            Button("Create") {
                vm.createProfile(name: newProfileName)
            }
        }
        .sheet(isPresented: $showSetupSheet) {
            SetupGuideSheet()
        }
    }
}

struct SetupGuideSheet: View {
    @EnvironmentObject private var vm: KeyFitViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Enable KeyFit") {
                    setupRow(number: "1", text: "Open iOS Settings → General → Keyboard → Keyboards")
                    setupRow(number: "2", text: "Tap Add New Keyboard and choose KeyFit")
                    setupRow(number: "3", text: "Tap KeyFit and turn on Allow Full Access so your trained layout syncs")
                }

                Section("Preferences") {
                    Toggle("Key haptics", isOn: Binding(
                        get: { vm.state.hapticsEnabled },
                        set: { vm.setHaptics($0) }
                    ))
                    .tint(.keyFitSwitchTint)
                }

                Section {
                    Button("Open iOS Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    }
                    .foregroundStyle(.primary)
                }
            }
            .navigationTitle("Setup")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .foregroundStyle(.primary)
                }
            }
        }
        .presentationDetents([.medium])
    }

    private func setupRow(number: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(number)
                .font(.system(size: 13, weight: .semibold))
                .frame(width: 22, height: 22)
                .background(Circle().fill(Color.primary.opacity(0.10)))
            Text(text)
                .font(.system(size: 14))
        }
        .padding(.vertical, 2)
    }
}
