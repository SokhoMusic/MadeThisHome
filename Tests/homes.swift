
let sample:[String:Any]=["households":[["id":"mine","name":"Мой дом"],["id":"guest","name":"Общий дом","rooms":["kitchen"],"scenarios":["evening"]]],"rooms":[["id":"kitchen","name":"Кухня","devices":["lamp"]]],"devices":[["id":"lamp","type":"devices.types.light","name":"Свет"],["id":"lamp","type":"devices.types.light","name":"Свет"],["id":"ac","name":"Климат","household_id":"extra"]],"scenarios":[["id":"evening","name":"Вечер"]]]
let normalized = HomeDirectory.normalize(sample)
func list(_ k:String)->[[String:Any]] { normalized[k] as! [[String:Any]] }
assert(list("rooms")[0]["household_id"] as? String=="guest")
assert(list("scenarios")[0]["household_id"] as? String=="guest")
assert(list("devices").count==2 && list("households").count==3)
assert(list("devices").first(where:{$0["id"] as? String=="lamp"})?["household_id"] as? String=="guest")
print("Guest and inferred household checks passed")
