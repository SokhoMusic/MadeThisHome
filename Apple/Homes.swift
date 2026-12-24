import Foundation

// Only use memberships and objects in the current user's own API response.
enum HomeDirectory {
    typealias Row = [String:Any]
    static func canFetch(_ key:String) -> Bool {
        key != "actions" && key.range(of:"^[A-Za-z0-9_-]{1,128}$",options:.regularExpression) != nil
    }
    static func normalize(_ input:Row) -> Row {
        func id(_ value:Any?) -> String {
            if let value = value as? String { return value }
            guard let row = value as? Row else { return "" }
            return row["id"] as? String ?? row["device_id"] as? String ?? ""
        }
        func collection(_ row:Row,_ name:String) -> [Any] {
            let ids = String(name.dropLast()) + "_ids"
            return (row[name] as? [Any] ?? []) + (row[ids] as? [Any] ?? [])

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
        var groups:[String:Row]=[:], rooms:[String:Row]=[:], devices:[String:Row]=[:], scenes:[String:Row]=[:]
        func add(_ entries:Any?, _ table:inout [String:Row], _ house:String = "") {
            for entry in entries as? [Any] ?? [] {
                let key=id(entry)
                guard !key.isEmpty else { continue }
                var item=table[key] ?? [:]
                let previous=household(item)
                let fields = entry as? Row ?? [:]
                let refs = collection(item,"devices") + collection(fields,"devices")
                for (field,v) in fields where !(v is NSNull) {
                    if let text=v as? String, text.isEmpty {continue}
                    if let list=v as? [Any], list.isEmpty, item[field] != nil {continue}
                    item[field]=v
                }
                if !refs.isEmpty { item["devices"]=refs; item.removeValue(forKey:"device_ids") }
                item["id"]=key
                let h=household(item)
                let resolved=h.isEmpty ? (previous.isEmpty ? house : previous) : h
                item["household_id"]=resolved
                ensure(resolved,(item["household"] as? Row)?["name"] as? String)
                table[key]=item
            }
        }
        let houses = (input["households"] as? [Row] ?? []) + (input["shared_households"] as? [Row] ?? [])
        for h in houses {
            let key=id(h)
            guard !key.isEmpty else {continue}
            ensure(key,h["name"] as? String)
            add(collection(h,"rooms"),&rooms,key)
            add(collection(h,"devices"),&devices,key)
            add(collection(h,"groups"),&groups,key)
            add(h["scenarios"],&scenes,key)
        }
        add(collection(input,"rooms"),&rooms)
        add(collection(input,"devices"),&devices)
        add(input["shared_devices"],&devices)
        add(collection(input,"groups"),&groups)
        add(input["scenarios"],&scenes)
        for (rid,r) in rooms {
            add(r["devices"],&devices,household(r))
            let keys:[String]=(r["devices"] as? [Any] ?? []).map { id($0) }
            rooms[rid]?["devices"]=keys
            for key in keys where id(devices[key]?["room"]).isEmpty && id(devices[key]?["room_id"]).isEmpty {
                devices[key]?["room"]=rid
            }
        }
        for g in groups.values {
            add(g["devices"],&devices,household(g))

        }
        for (key,d) in devices {
            let rid=id(d["room"]).isEmpty ? id(d["room_id"]) : id(d["room"])
            devices[key]?["room"]=rid
            if let embedded=d["room"] as? Row,!rid.isEmpty,rooms[rid]==nil {
                rooms[rid]=["id":rid,"name":embedded["name"] as? String ?? "Комната","household_id":household(embedded)]
                ensure(household(embedded))
            }
            if household(rooms[rid] ?? [:]).isEmpty && !household(d).isEmpty { rooms[rid]?["household_id"]=household(d) }
        }
        for (key,d) in devices where household(d).isEmpty {
            devices[key]?["household_id"]=household(rooms[id(d["room"])] ?? [:])
        }
        // An explicit household wins over a stale room assignment.
        for (key,d) in devices {
            let rid = id(d["room"])
            let owner = household(rooms[rid] ?? [:])
            if !owner.isEmpty && !household(d).isEmpty && owner != household(d) { devices[key]?["room"]="" }
        }
        var result=input
        result["rooms"]=Array(rooms.values)
        result["devices"]=Array(devices.values)
        result["households"]=homes
        result["scenarios"]=Array(scenes.values)
        return result
    }
}
