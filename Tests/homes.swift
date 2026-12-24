
let sample:[String:Any]=["households":[["id":"mine","name":"Мой дом"],["id":"guest","name":"Общий дом","rooms":["kitchen"],"scenarios":["evening"]]],"rooms":[["id":"kitchen","name":"Кухня","devices":["lamp"]]],"devices":[["id":"lamp","type":"devices.types.light","name":"Свет"],["id":"lamp","type":"devices.types.light","name":"Свет"],["id":"ac","name":"Климат","household_id":"extra"]],"scenarios":[["id":"evening","name":"Вечер"]]]
let normalized = HomeDirectory.normalize(sample)
func list(_ k:String)->[[String:Any]] { normalized[k] as! [[String:Any]] }
assert(list("rooms")[0]["household_id"] as? String=="guest")
assert(list("scenarios")[0]["household_id"] as? String=="guest")
assert(list("devices").count==2 && list("households").count==3)
assert(list("devices").first(where:{$0["id"] as? String=="lamp"})?["household_id"] as? String=="guest")
print("Guest and inferred household checks passed")
let shared:[String:Any]=[
 "households":[["id":"mine","rooms":["private"]]],
 "shared_households":[["id":"guest","rooms":[["id":"room","devices":["linked","lamp"]]],"groups":["group"]]],
 "groups":[["id":"group","device_ids":["plug","lamp"]]],
 "devices":[["id":"lamp","name":"Свет","room_id":"room"],["id":"foreign","name":"Своя","household_id":"mine","room":"room"]],
 "rooms":[["id":"room","name":"Кухня","devices":[["device_id":"nested","name":"Чайник"]]]]]
let merged = HomeDirectory.normalize(shared)
let devices = merged["devices"] as! [[String:Any]]
let guest = devices.filter { $0["household_id"] as? String == "guest" }
assert(Set(guest.compactMap{$0["id"] as? String}) == Set(["linked","lamp","nested","plug"]))
assert(devices.count==5)
assert(devices.first{$0["id"] as? String=="foreign"}?["room"] as? String=="")
assert(!HomeDirectory.canFetch("actions") && !HomeDirectory.canFetch("../bad") && HomeDirectory.canFetch("lamp-1"))
