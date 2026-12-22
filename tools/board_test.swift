import Foundation
let devices = (0..<23).map { i in HomeTile(id:"d\(i)",title:"Лампа",symbol:"lightbulb",value:"",lit:i%2==0,online:i != 1,favorite:i == 19) }
let scenes = (0..<11).map { i in HomeTile(id:"scene:\(i)",title:"Сцена",symbol:"play",value:"",lit:false,scene:true,favorite:i==6) }
let snap = HomeSnapshot(date:Date(),tiles:devices+scenes,readings:Readings(temperature:23,humidity:43,co2:640,energy:1.55,hourly:[20,nil,23]))
let data = try JSONEncoder().encode(snap)
let copy = try JSONDecoder().decode(HomeSnapshot.self,from:data)
assert(snap==copy && snap.running==12 && snap.reachable==22)
assert(snap.list(for:"automatic").map(\.id)==["d19","scene:6"])
assert(snap.list(for:"home")==devices)
assert(snap.list(for:"scenes")==scenes)
assert(HomeSnapshot(date:Date(),tiles:[devices[0]]).list(for:"automatic").isEmpty)
for mode in ["home","automatic","scenes"] {
    for capacity in [1,3,9] {
        let list = snap.list(for:mode)
        let count = BoardPage(list,capacity:capacity,page:0).total
        let all = (0..<count).flatMap { BoardPage(list,capacity:capacity,page:$0).items }
        assert(all==list)
        assert(BoardPage(list,capacity:capacity,page:99).number==count-1)
    }
}
assert(BoardPage([],capacity:3,page:10).items.isEmpty)
print("All devices, scenes, mixed favourites, statistics and pagination passed")
