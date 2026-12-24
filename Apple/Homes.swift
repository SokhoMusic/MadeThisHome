import Foundation

// Only use memberships and objects in the current user's own API response.
enum HomeDirectory {
    typealias Row = [String:Any]
    static func normalize(_ input:Row) -> Row {
        func id(_ value:Any?) -> String {
            (value as? String) ?? ((value as? Row)?["id"] as? String) ?? ""
        }
        func household(_ row:Row) -> String {
            let key = id(row["household_id"])
            return key.isEmpty ? id(row["household"]) : key
        }
        var homes:[Row] = [], known=Set<String>()
        func ensure(_ key:String, _ name:String? = nil) {
            guard !key.isEmpty, known.insert(key).inserted else { return }
            homes.append(["id":key,"name":name ?? "Дом \(homes.count+1)"])
        }
        var rooms:[String:Row]=[:], devices:[String:Row]=[:], scenes:[String:Row]=[:]
        func add(_ entries:Any?, _ table:inout [String:Row], _ house:String = "") {
            for entry in entries as? [Any] ?? [] {
                let key=id(entry)
                guard !key.isEmpty else { continue }
                var item=table[key] ?? [:]
                let previous=household(item)
                item.merge(entry as? Row ?? [:]) { _,new in new }
                item["id"]=key
                let h=household(item)
                let resolved=h.isEmpty ? (previous.isEmpty ? house : previous) : h
                item["household_id"]=resolved
                ensure(resolved,(item["household"] as? Row)?["name"] as? String)
                table[key]=item
            }
        }
        for h in input["households"] as? [Row] ?? [] {
            let key=id(h)
            guard !key.isEmpty else {continue}
            ensure(key,h["name"] as? String)
            add(h["rooms"],&rooms,key)
            add(h["devices"],&devices,key)
            add(h["scenarios"],&scenes,key)
        }
        add(input["rooms"],&rooms)
        add(input["devices"],&devices)
        add(input["scenarios"],&scenes)
        for (rid,r) in rooms {
            add(r["devices"],&devices,household(r))
            let keys:[String]=(r["devices"] as? [Any] ?? []).map { id($0) }
            rooms[rid]?["devices"]=keys
            for key in keys where id(devices[key]?["room"]).isEmpty { devices[key]?["room"]=rid }
        }
        for (key,d) in devices {
            let rid=id(d["room"]).isEmpty ? id(d["room_id"]) : id(d["room"])
            devices[key]?["room"]=rid
            if household(rooms[rid] ?? [:]).isEmpty && !household(d).isEmpty { rooms[rid]?["household_id"]=household(d) }
        }
        for (key,d) in devices where household(d).isEmpty {
            devices[key]?["household_id"]=household(rooms[id(d["room"])] ?? [:])
        }
        var result=input
        result["rooms"]=Array(rooms.values)
        result["devices"]=devices.values.filter { $0["name"] != nil || $0["type"] != nil }
        result["households"]=homes
        result["scenarios"]=Array(scenes.values)
        return result
    }
}
