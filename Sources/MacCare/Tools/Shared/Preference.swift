import Foundation

/// Loads and saves small Codable settings.
@MainActor
struct Preference<Value: Codable> {
    let key: String
    let defaultValue: Value
    var defaults = UserDefaults.standard

    func load() -> Value {
        guard let data = defaults.data(forKey: key) else { return defaultValue }
        return (try? JSONDecoder().decode(Value.self, from: data)) ?? defaultValue
    }

    func save(_ value: Value) {
        if let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: key) }
    }
}
