import Foundation

struct HomeTile: Codable, Equatable, Identifiable {
    let id, title, symbol: String
    var value: String
    var lit: Bool
    var actionable = false
    var scene = false
    var online = true
    var favorite = false
    var url: URL {
        var parts = URLComponents(string: scene ? "madethishome://scenes" : "madethishome://device")!
        parts.queryItems = [URLQueryItem(name:"id",value:id)]
        return parts.url!
    }
}

struct Readings: Codable, Equatable {
    var temperature: Double?
    var humidity: Double?
    var co2: Double?
    var energy: Double?
    var hourly: [Double?] = []
}

struct HomeSnapshot: Codable,Equatable {
    let date: Date
    var tiles: [HomeTile]
    var readings = Readings()
    var devices: [HomeTile] { tiles.filter { !$0.scene } }
    var running:Int { devices.filter { $0.lit }.count }
    var reachable:Int { devices.filter { $0.online }.count }
    func list(for mode:String) -> [HomeTile] {
        switch mode {
        case "home": return devices
        case "scenes": return tiles.filter { $0.scene }
        case "automatic": return tiles.filter { $0.favorite }
        default: return []
        }
    }
}

struct BoardPage {
    let number, total: Int
    let items:[HomeTile]
    init(_ list:[HomeTile],capacity:Int,page:Int) {
        let n = max(1,capacity)
        total = max(1,(list.count+n-1)/n)
        number = min(total-1,max(0,page))
        items = Array(list.dropFirst(number*n).prefix(n))
    }
}
