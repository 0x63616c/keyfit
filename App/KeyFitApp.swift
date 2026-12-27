import SwiftUI
import KeyFitCore

@MainActor
final class KeyFitViewModel: ObservableObject {
    @Published var state: KeyFitState
    @Published private(set) var undoStack: [KeyboardProfile] = []

    private let store = KeyFitStore()

    init() {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-keyfit-demo-reset") {
            store.reset()
            UserDefaults.standard.removeObject(forKey: "co.worldwidewebb.keyfit.state.v1")
        }
        #endif
        self.state = store.load()
    }

    var activeProfile: KeyboardProfile {
        get { state.activeProfile }
        set {
            state.activeProfile = newValue
            persist()
        }
    }

    var canUndo: Bool { !undoStack.isEmpty }

    func selectProfile(_ id: UUID) {
        guard state.profiles.contains(where: { $0.id == id }) else { return }
        undoStack.removeAll()
        state.activeProfileID = id
        persist()
    }

    func createProfile(name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let profile = KeyboardProfile(name: trimmed, isBuiltIn: false)
        state.profiles.append(profile)
        state.activeProfileID = profile.id
        undoStack.removeAll()
        persist()
    }

    func renameProfile(_ id: UUID, to newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let idx = state.profiles.firstIndex(where: { $0.id == id }) else { return }
        state.profiles[idx].name = trimmed
        persist()
    }

    func deleteProfile(_ id: UUID) {
        guard state.profiles.count > 1,
              let idx = state.profiles.firstIndex(where: { $0.id == id }),
              !state.profiles[idx].isBuiltIn else { return }
        state.profiles.remove(at: idx)
        if state.activeProfileID == id {
            state.activeProfileID = state.profiles[0].id
        }
        undoStack.removeAll()
        persist()
    }

    func pushUndoSnapshot() {
        undoStack.append(activeProfile)
        if undoStack.count > 30 {
            undoStack.removeFirst()
        }
    }

    func undo() {
        guard let previous = undoStack.popLast() else { return }
        state.activeProfile = previous
        persist()
    }

    func applyTrainedAdaptations(_ adaptations: [String: KeyAdaptation]) {
        pushUndoSnapshot()
        var updated = activeProfile
        updated.trainedAdaptations = adaptations
        updated.adaptations = adaptations
        updated.hasCompletedTraining = true
        state.activeProfile = updated
        state.useAdaptiveLayout = true
        persist()
    }

    func restoreTrainedPositions() {
        pushUndoSnapshot()
        var updated = activeProfile
        updated.restoreTrainedPositions()
        state.activeProfile = updated
        persist()
    }

    func updateProfileFromKeyboard(_ updated: KeyboardProfile) {
        state.activeProfile = updated
        persist()
    }

    func setUseAdaptive(_ enabled: Bool) {
        state.useAdaptiveLayout = enabled
        persist()
    }

    func setHaptics(_ enabled: Bool) {
        state.hapticsEnabled = enabled
        persist()
    }

    func setLiveTypoLearning(_ enabled: Bool) {
        var updated = activeProfile
        updated.liveTypoLearningEnabled = enabled
        state.activeProfile = updated
        persist()
    }

    func reloadFromStore() {
        state = store.load()
    }

    private func persist() {
        store.save(state)
    }
}

@main
struct KeyFitApp: App {
    @StateObject private var vm = KeyFitViewModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environmentObject(vm)
                #if DEBUG
                .onAppear { DemoPlayback.startIfNeeded() }
                #endif
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        vm.reloadFromStore()
                    }
                }
        }
    }
}

struct RootTabView: View {
    @State private var selectedTab: Int = 0

    var body: some View {
        TabView(selection: $selectedTab) {
            HomeView(onOpenTraining: { selectedTab = 1 })
                .tabItem {
                    Label("Play", systemImage: "keyboard")
                }
                .tag(0)

            TrainingView(onFinishGoToAdjust: { selectedTab = 2 })
                .tabItem {
                    Label("Train", systemImage: "scope")
                }
                .tag(1)

            AdjustKeysView()
                .tabItem {
                    Label("Adjust", systemImage: "slider.horizontal.3")
                }
                .tag(2)
        }
        .tint(.primary)
        #if DEBUG
        .onReceive(NotificationCenter.default.publisher(for: .keyfitDemoTab)) { note in
            if let tab = note.object as? Int {
                selectedTab = tab
            }
        }
        #endif
    }
}
