#if DEBUG
import SwiftUI
import KeyFitCore

extension Notification.Name {
    static let keyfitDemoTab = Notification.Name("keyfit.demo.tab")
    static let keyfitDemoTrainingTap = Notification.Name("keyfit.demo.trainingTap")
    static let keyfitDemoAdjust = Notification.Name("keyfit.demo.adjust")
    static let keyfitDemoKey = Notification.Name("keyfit.demo.key")
    static let keyfitDemoReady = Notification.Name("keyfit.demo.ready")
}

enum DemoPlayback {
    static var enabled: Bool {
        ProcessInfo.processInfo.arguments.contains("-keyfit-demo-play")
    }

    private static var readyObserver: NSObjectProtocol?

    static func startIfNeeded() {
        guard enabled else { return }
        readyObserver = NotificationCenter.default.addObserver(
            forName: .keyfitDemoReady,
            object: nil,
            queue: .main
        ) { note in
            if let name = note.object as? String {
                Task { @MainActor in
                    ready.insert(name)
                }
            }
        }
        Task { @MainActor in
            await run()
        }
    }

    @MainActor
    private static func run() async {
        signalAppearance("light")
        await sleep(2.2)

        setTab(1)
        await waitForReady("training")
        await sleep(1.3)

        let lines = TrainingSession.lines
        var tapIndex = 0
        for (lineIndex, line) in lines.enumerated() {
            for ch in line where ch != " " {
                let letter = String(ch)
                NotificationCenter.default.post(
                    name: .keyfitDemoTrainingTap,
                    object: nil,
                    userInfo: ["letter": letter, "index": tapIndex]
                )
                tapIndex += 1
                await sleep(0.075)
            }
            if lineIndex < lines.count - 1 {
                await sleep(0.55)
            }
        }

        await sleep(2.8)
        setTab(2)
        await waitForReady("adjust")
        await sleep(1.4)

        await animateAdjust(letter: "g", dx: 0.05, dy: 0.08, duration: 1.3)
        await sleep(0.6)
        await animateAdjust(letter: "k", dx: -0.045, dy: -0.06, duration: 1.2)
        await sleep(0.6)
        NotificationCenter.default.post(name: .keyfitDemoAdjust, object: nil, userInfo: ["select": "a"])
        await sleep(1.5)

        setTab(0)
        await waitForReady("keyboard")
        await sleep(1.2)

        for ch in "hello" {
            press(String(ch))
            await sleep(0.28)
        }
        await sleep(0.35)
        press("shift")
        await sleep(0.35)
        press("k")
        await sleep(0.28)
        for ch in "eyfit" {
            press(String(ch))
            await sleep(0.26)
        }
        press("space")
        await sleep(0.35)
        for ch in "today" {
            press(String(ch))
            await sleep(0.26)
        }
        await sleep(0.7)

        press("mode")
        await sleep(0.8)
        press("2")
        await sleep(0.35)
        press("7")
        await sleep(0.7)
        press("symbols")
        await sleep(0.8)
        press("#")
        await sleep(0.35)
        press("+")
        await sleep(0.7)
        press("letters")
        await sleep(0.6)
        press("backspace")
        await sleep(0.4)
        press("backspace")
        await sleep(0.7)
        press("s")
        await sleep(0.35)
        press("backspace")
        await sleep(0.35)
        press("a")
        await sleep(1.0)

        signalAppearance("dark")
        await sleep(3.2)
        signalAppearance("done")
    }

    private static func setTab(_ tab: Int) {
        NotificationCenter.default.post(name: .keyfitDemoTab, object: tab)
    }

    private static func press(_ key: String) {
        NotificationCenter.default.post(name: .keyfitDemoKey, object: key)
    }

    @MainActor
    private static func animateAdjust(letter: String, dx: Double, dy: Double, duration: Double) async {
        let steps = 16
        for step in 1...steps {
            let t = Double(step) / Double(steps)
            NotificationCenter.default.post(
                name: .keyfitDemoAdjust,
                object: nil,
                userInfo: ["letter": letter, "dx": dx * t, "dy": dy * t, "begin": step == 1]
            )
            await sleep(duration / Double(steps))
        }
    }

    @MainActor
    private static func waitForReady(_ name: String) async {
        if ready.contains(name) { return }
        for _ in 0..<40 {
            if ready.contains(name) { return }
            await sleep(0.1)
        }
    }

    @MainActor
    static var ready: Set<String> = []

    private static func sleep(_ seconds: Double) async {
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }

    static func signalAppearance(_ value: String) {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("keyfit-demo-appearance")
        try? value.write(to: url, atomically: true, encoding: .utf8)
    }
}
#endif
