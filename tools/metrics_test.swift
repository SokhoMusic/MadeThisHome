import Foundation
let hour = 3600.0
let day = Date(timeIntervalSince1970:1748779200)
var book = MeterBook()
for i in 0...60 {
    _ = book.observe(id:"lamp",on:true,watts:1000,at:day.addingTimeInterval(Double(i)*60))
}
let totals = book.totals(from:day,to:day.addingTimeInterval(86400),ids:["lamp"])
assert(abs(totals["lamp"]!.kWh-1)<0.000001 && totals["lamp"]!.seconds == hour)
assert(book.events.isEmpty)
_ = book.observe(id:"lamp",on:false,watts:0,at:day.addingTimeInterval(4*hour))
assert(book.events.count==1 && !book.events[0].on)
assert(book.totals(from:day,to:day.addingTimeInterval(86400),ids:["lamp"])["lamp"]!.seconds == hour)
assert(book.totals(from:day,to:day.addingTimeInterval(86400),ids:["other"]).isEmpty)
let midnight = Calendar.current.startOfDay(for:day)
_ = book.observe(id:"fan",on:true,watts:0,at:midnight.addingTimeInterval(-60))
_ = book.observe(id:"fan",on:true,watts:120,at:midnight.addingTimeInterval(60))
let before = book.totals(from:midnight.addingTimeInterval(-90000),to:midnight,ids:["fan"])["fan"]!
assert(before.seconds == 60 && abs(before.kWh-0.0005)<0.000001)
assert(Comfort.scores([:]).0 == nil && Comfort.scores([:]).1 == nil)
assert(Comfort.scores(["co2_level":[600],"temperature":[22],"humidity":[50]]).1 == 100)
assert(Comfort.scores(["co2_level":[2000]]).0 == 0)
let reload = try JSONDecoder().decode(MeterBook.self,from:JSONEncoder().encode(book))
assert(reload.events.count==1)
print("Meter, midnight split, gaps, comfort, switching and persistence OK")
