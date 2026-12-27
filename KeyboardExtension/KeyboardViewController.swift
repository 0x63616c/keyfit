import UIKit
import KeyFitCore

final class KeyboardViewController: UIInputViewController, AdaptiveKeyboardDelegate {
    private let store = KeyFitStore()
    private var state = KeyFitState()
    private var keyboardView: AdaptiveKeyboardUIView!
    private var heightConstraint: NSLayoutConstraint?

    /// Native iOS portrait keyboard content height (above the system globe/dictation bar).
    private static let portraitContentHeight: CGFloat = 216
    private static let landscapeContentHeight: CGFloat = 162

    override func viewDidLoad() {
        super.viewDidLoad()
        state = store.load()

        // Stay transparent so the keys sit directly on iOS's rounded keyboard sheet instead of
        // painting an opaque rectangle with mismatched edges and square corners.
        view.backgroundColor = .clear
        view.isOpaque = false
        inputView?.backgroundColor = .clear
        inputView?.isOpaque = false

        keyboardView = AdaptiveKeyboardUIView(profile: state.activeProfile)
        keyboardView.useAdaptive = state.useAdaptiveLayout
        keyboardView.hapticsEnabled = state.hapticsEnabled
        keyboardView.includeGlobe = needsInputModeSwitchKey
        keyboardView.delegate = self
        keyboardView.backgroundColor = .clear
        keyboardView.isOpaque = false
        keyboardView.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(keyboardView)
        let h = view.heightAnchor.constraint(equalToConstant: Self.portraitContentHeight)
        h.priority = UILayoutPriority(999)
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
        view.backgroundColor = .clear
        inputView?.backgroundColor = .clear
        // Pick up training / adjustments made in the companion app since the keyboard was last shown.
        reloadStateFromSharedStore()
        syncHostTraits()
    }

    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        syncHostTraits()
        updateHeightForCurrentSize()
    }

    override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        syncHostTraits()
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        syncHostTraits()
    }

    override func selectionDidChange(_ textInput: UITextInput?) {
        super.selectionDidChange(textInput)
        syncHostTraits()
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        syncHostTraits()
    }

    /// Mirrors host state: whether iOS wants us to draw our own globe key, and the field's return key.
    private func syncHostTraits() {
        guard keyboardView != nil else { return }
        keyboardView.includeGlobe = needsInputModeSwitchKey
        keyboardView.returnKeyStyle = AdaptiveKeyboardUIView.ReturnKeyStyle(textDocumentProxy.returnKeyType ?? UIReturnKeyType.default)
    }

    private func updateHeightForCurrentSize() {
        guard let heightConstraint else { return }
        let landscape = view.bounds.width > view.bounds.height && view.bounds.height > 0
            && traitCollection.verticalSizeClass == .compact
        let target = landscape ? Self.landscapeContentHeight : Self.portraitContentHeight
        if heightConstraint.constant != target {
            heightConstraint.constant = target
        }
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
        // Live typo learning: persist the nudged layout to the App Group so the companion app
        // and future keyboard sessions see it. Requires Allow Full Access (see README).
        state.activeProfile = profile
        store.save(state)
    }
}
