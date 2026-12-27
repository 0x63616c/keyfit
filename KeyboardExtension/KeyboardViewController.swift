import UIKit
import KeyFitCore

final class KeyboardViewController: UIInputViewController, AdaptiveKeyboardDelegate {
    private let store = KeyFitStore()
    private var state = KeyFitState()
    private var keyboardView: AdaptiveKeyboardUIView!
    private var heightConstraint: NSLayoutConstraint?

    override func viewDidLoad() {
        super.viewDidLoad()
        state = store.load()

        keyboardView = AdaptiveKeyboardUIView(profile: state.activeProfile)
        keyboardView.useAdaptive = state.useAdaptiveLayout
        keyboardView.hapticsEnabled = state.hapticsEnabled
        keyboardView.includeGlobe = needsInputModeSwitchKey
        keyboardView.delegate = self
        keyboardView.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(keyboardView)
        let h = keyboardView.heightAnchor.constraint(equalToConstant: 236)
        h.priority = .defaultHigh
        heightConstraint = h

        NSLayoutConstraint.activate([
            keyboardView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            keyboardView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            keyboardView.topAnchor.constraint(equalTo: view.topAnchor),
            keyboardView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            h,
        ])
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        reloadStateFromSharedStore()
    }

    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        keyboardView.includeGlobe = needsInputModeSwitchKey
    }

    private func reloadStateFromSharedStore() {
        state = store.load()
        keyboardView.profile = state.activeProfile
        keyboardView.useAdaptive = state.useAdaptiveLayout
        keyboardView.hapticsEnabled = state.hapticsEnabled
    }

    // MARK: - AdaptiveKeyboardDelegate

    func keyboardDidInsertText(_ text: String) {
        textDocumentProxy.insertText(text)
    }

    func keyboardDidDeleteBackward() {
        textDocumentProxy.deleteBackward()
    }

    func keyboardDidPressReturn() {
        textDocumentProxy.insertText("\n")
    }

    func keyboardDidRequestNextKeyboard() {
        advanceToNextInputMode()
    }

    func keyboardDidUpdateProfile(_ profile: KeyboardProfile) {
        state.activeProfile = profile
        store.save(state)
    }
}
