import Foundation

public final class KeyFitStore {
    public static let appGroupID = "group.co.worldwidewebb.keyfit"
    private static let stateKey = "co.worldwidewebb.keyfit.state.v1"

    private let defaults: UserDefaults
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    public init(suiteName: String? = KeyFitStore.appGroupID) {
        if let suite = suiteName, let shared = UserDefaults(suiteName: suite) {
            self.defaults = shared
        } else {
            self.defaults = .standard
        }
    }

    public init(userDefaults: UserDefaults) {
        self.defaults = userDefaults
    }

    public func load() -> KeyFitState {
        guard let data = defaults.data(forKey: Self.stateKey),
              let state = try? decoder.decode(KeyFitState.self, from: data) else {
            return KeyFitState()
        }
        return state
    }

    public func save(_ state: KeyFitState) {
        guard let data = try? encoder.encode(state) else { return }
        defaults.set(data, forKey: Self.stateKey)
    }

    public func reset() {
        defaults.removeObject(forKey: Self.stateKey)
    }
}
