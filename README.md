# KeyFit

Adaptive English-only iOS keyboard that learns your thumb geometry and reshapes every QWERTY key to fit your hands.

## Architecture
- `Sources/KeyFitCore`: Pure Swift Voronoi-style row-preserving polygon engine (`AdaptiveLayoutEngine`), 5-line blind-tap `TrainingSession`, live backspace `TypoLearner`, and App Group `KeyFitStore`.
- `App/`: SwiftUI companion app (Live Playground, 5-line Blind Training with morph reveal, interactive Adjust Keys with drag-to-move, per-key width/height, Middle row width, and Key spacing).
- `KeyboardExtension/`: Real iOS `UIInputViewController` (`co.worldwidewebb.keyfit.keyboard`) sharing `AdaptiveKeyboardUIView` and App Group `group.co.worldwidewebb.keyfit`.
