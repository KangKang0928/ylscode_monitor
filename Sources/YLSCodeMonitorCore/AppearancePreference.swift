import Foundation

public enum AppearancePreference: String, CaseIterable, Equatable {
    case system
    case light
    case dark

    public init(storedValue: String?) {
        self = storedValue.flatMap(AppearancePreference.init(rawValue:)) ?? .system
    }

    public var storedValue: String {
        rawValue
    }

    public var displayName: String {
        switch self {
        case .system:
            return "跟随系统"
        case .light:
            return "浅色"
        case .dark:
            return "深色"
        }
    }
}
