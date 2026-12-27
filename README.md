# KeyFit

<p align="center">
  <img src="docs/hero.png" alt="KeyFit: blind-tap training, drag-to-adjust keys, and the adapted keyboard in Dark Mode" width="100%">
</p>

An open-source adaptive iOS keyboard that fits your fingers. KeyFit learns where your thumbs actually land and reshapes every QWERTY key around them.

<p align="center">
  <img src="docs/demo.gif" alt="KeyFit demo: blind-tap training, adjusting keys, and typing on the adapted keyboard" width="320">
</p>

## What it does

- **5-line blind-tap calibration.** Tap where you expect each highlighted letter inside a blank frame. Five short lines are enough to learn your reach.
- **Voronoi-style key shapes.** Each key becomes a rounded polygon that claims the space closest to your taps, while rows stay in QWERTY order.
- **Drag to adjust.** Move any letter key directly; neighboring keys reshape live. Undo, restore the trained positions, and tune middle-row width and key spacing.
- **Self-adapts on typos.** When you backspace and retype, KeyFit treats the correction as a signal and nudges that key toward where you meant to tap.
- **On-device only.** Native Swift. Learned layouts stay in an App Group shared by the app and the keyboard extension. No network requests.

<p align="center">
  <img src="docs/screenshots/train.jpg" alt="Blind-tap training" width="240">
  <img src="docs/screenshots/adjust.jpg" alt="Drag to adjust keys" width="240">
  <img src="docs/screenshots/dark.jpg" alt="Adapted keyboard in Dark Mode" width="240">
</p>

## Quickstart

Requires Xcode 16 or later and iOS 17 or later. The keyboard has to run on a device to be enabled in Settings; the Simulator works for the app itself.

```sh
brew install xcodegen
git clone https://github.com/0x63616c/keyfit.git
cd keyfit/ios
xcodegen generate
open KeyFit.xcodeproj
```

Then in Xcode:

1. Select the **KeyFit** target → Signing & Capabilities, and choose your Team. Do the same for **KeyFitKeyboard**. The project defaults to team `X9E4HG27NK`; replace it with yours, or pass `DEVELOPMENT_TEAM=YOURTEAMID` to `xcodebuild`.
2. Change the bundle identifiers (`co.worldwidewebb.keyfit` and `co.worldwidewebb.keyfit.keyboard`) if you are signing with a different team.
3. Set the App Group on both targets to an App Group your team owns, and update `appGroupID` in `Sources/KeyFitCore/KeyFitStore.swift` to match. The default is `group.co.worldwidewebb.keyfit`.
4. Build and run **KeyFit** on your iPhone.

Enable the keyboard in **Settings → General → Keyboard → Keyboards → Add New Keyboard → KeyFit**, and turn on **Allow Full Access** so the keyboard can read the layout you trained in the app. Then open KeyFit and complete the training.

Core engine tests run anywhere Swift runs:

```sh
swift test
```

## Architecture

| Path | Role |
| --- | --- |
| `Sources/KeyFitCore` | Pure Swift engine: row-preserving Voronoi-style polygons (`AdaptiveLayoutEngine`), the 5-line blind-tap `TrainingSession`, backspace typo learning (`TypoLearner`), and the App Group `KeyFitStore`. |
| `App/` | SwiftUI companion app: live playground, blind training with the morph reveal, and Adjust Keys. |
| `App/Shared/AdaptiveKeyboardUIView.swift` | UIKit keyboard view shared by the app and the extension. |
| `KeyboardExtension/` | The `UIInputViewController` keyboard that loads the trained layout from the App Group. |
| `Tests/` | Unit tests for the core engine. |

## Inspiration

KeyFit is inspired by the Nolu adaptive keyboard concept by [@ta1yo1022](https://x.com/ta1yo1022).

## License

[MIT](LICENSE) © 2026 Calum Webb
