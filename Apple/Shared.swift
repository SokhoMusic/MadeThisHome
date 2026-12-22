import Foundation
#if os(macOS)
import Security
#endif
extension HomeSnapshot {
    static var store: UserDefaults? {
        let id = QuickAccess.group
        #if os(macOS)
        guard let task = SecTaskCreateFromSelf(nil),
              let groups = SecTaskCopyValueForEntitlement(task,"com.apple.security.application-groups" as CFString,nil) as? [String],
              groups.contains(id) else { return nil }
        #endif
        guard !id.isEmpty,FileManager.default.containerURL(forSecurityApplicationGroupIdentifier:id) != nil else { return nil }
        return UserDefaults(suiteName:id)
    }
    static let key = "widget.v3"
    static var file:URL? {
        guard store != nil else { return nil }
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier:QuickAccess.group)?.appendingPathComponent("board.json")
    }
    static func read() -> HomeSnapshot? {
        let data:Data?
        if let file { data = try? Data(contentsOf:file) }
        else { data = UserDefaults.standard.data(forKey:key) }
        guard let data else { return nil }
        return try? JSONDecoder().decode(Self.self,from:data)
    }
    static func write(_ tiles:[HomeTile],readings:Readings? = nil) {
        let stats = readings ?? (tiles.isEmpty ? Readings() : read()?.readings ?? Readings())
        let value = Self(date:Date(),tiles:tiles,readings:stats)
        guard let data = try? JSONEncoder().encode(value) else { return }
        if let file { try? data.write(to:file,options:.atomic) }
        else { UserDefaults.standard.set(data,forKey:key) }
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
