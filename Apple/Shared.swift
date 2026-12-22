import Foundation
struct HomeTile: Codable, Equatable, Identifiable {
    let id, title, symbol: String
    var value: String
    var lit: Bool
    var actionable = false
    var scene = false
    var url: URL {
        var parts = URLComponents(string: scene ? "madethishome://scenes" : "madethishome://device")!
        parts.queryItems = [URLQueryItem(name:"id",value:id)]
        return parts.url!
    }
}
struct HomeSnapshot: Codable {
    let date: Date
    let tiles: [HomeTile]
    static var store: UserDefaults? {
        let id = QuickAccess.group
        guard !id.isEmpty, FileManager.default.containerURL(forSecurityApplicationGroupIdentifier:id) != nil else { return nil }
        return UserDefaults(suiteName:id)
    }
    static let key = "widget.v2"
    static func read() -> HomeSnapshot? {
        guard let data = QuickAccess.defaults.data(forKey:key) else { return nil }
        return try? JSONDecoder().decode(Self.self,from:data)
    }
    static func write(_ tiles: [HomeTile]) {
        QuickAccess.defaults.set(try? JSONEncoder().encode(Self(date:Date(),tiles:tiles)),forKey:key)
    }
}
#if os(iOS)
import ActivityKit
struct ProcessAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var detail: String
        var fraction: Double?
    }
    var id, name, symbol: String
}
#endif
