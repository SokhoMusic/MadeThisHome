import Foundation

struct Consumption: Codable {
    var kWh = 0.0
    var seconds = 0.0
    mutating func add(_ other:Self) {
        kWh += other.kWh
        seconds += other.seconds
    }
    static func interval(start:Double,end:Double,watts:Double,next:Double) -> Self {
        let span = end-start
        guard span > 0,span <= 150,watts.isFinite,next.isFinite else { return Self() }
        return Self(kWh:(max(watts,0)+max(next,0))*0.5*span/3600000,seconds:span)
    }
}
struct PowerEvent: Codable,Identifiable {
    var id = UUID()
    let device: String
    let time: Date
    let on: Bool
}
struct MeterBook: Codable {
    var days = [String:[String:Consumption]]()
    var events = [PowerEvent]()
    private var switches = [String:Bool]()
    private var last = [String:[Double]]()
    init() {}
    static func day(_ date:Date) -> String {
        let c = Calendar(identifier:.gregorian).dateComponents([.year,.month,.day],from:date)
        return String(format:"%04d-%02d-%02d",c.year ?? 0,c.month ?? 0,c.day ?? 0)
    }
    mutating func observe(id:String,on:Bool?,watts:Double?,at now:Date) -> Bool {
        var changed = false
        if let on, switches[id] != on {
            if switches[id] != nil {
                events.insert(PowerEvent(device:id,time:now,on:on),at:0)
                if events.count > 5000 { events.removeLast() }
            }
            switches[id] = on
            changed = true
        }
        guard let watts,watts.isFinite else { last[id] = nil;return changed }
        let stamp = now.timeIntervalSince1970
        defer { last[id] = [stamp,watts] }
        guard let pair = last[id],pair.count == 2 else { return true }
        let usage = Consumption.interval(start:pair[0],end:stamp,watts:pair[1],next:watts)
        guard usage.seconds > 0 else { return true }
        let midnight = Calendar.current.startOfDay(for:now).timeIntervalSince1970
        if pair[0] < midnight {
            let frac = (midnight-pair[0])/usage.seconds
            let middle = pair[1]+(watts-pair[1])*frac
            days[Self.day(Date(timeIntervalSince1970:pair[0])),default:[:]][id,default:Consumption()].add(.interval(start:pair[0],end:midnight,watts:pair[1],next:middle))
            days[Self.day(now),default:[:]][id,default:Consumption()].add(.interval(start:midnight,end:stamp,watts:middle,next:watts))
        } else { days[Self.day(now),default:[:]][id,default:Consumption()].add(usage) }
        return true
    }
    func totals(from:Date,to:Date,ids:Set<String>) -> [String:Consumption] {
        let a = Self.day(from),b = Self.day(to)
        var results = [String:Consumption]()
        for (day,items) in days where day >= a && day < b {
            for (id,v) in items where ids.contains(id) { results[id,default:Consumption()].add(v) }
        }
        return results
    }
}
enum Comfort {
    static func mean(_ values:[Double]) -> Double? {
        let valid = values.filter(\.isFinite)
        return valid.isEmpty ? nil : valid.reduce(0,+)/Double(valid.count)
    }
    static func air(_ co2:Double) -> Double { max(0,min(100,100-(co2-600)/14)) }
    static func scores(_ values:[String:[Double]]) -> (Int?,Int?) {
        var parts = [Double]()
        let airScore = mean((values["co2_level"] ?? []).filter { $0>0 }.map(air))
        if let airScore { parts.append(airScore) }
        if let t = mean((values["temperature"] ?? []).map({ max(0,100-max(0,abs($0-22)-2)*10) })) { parts.append(t) }
        if let h = mean((values["humidity"] ?? []).map({ max(0,100-max(0,abs($0-50)-10)*2) })) { parts.append(h) }
        return (airScore.map { Int($0.rounded()) },mean(parts).map { Int($0.rounded()) })
    }
}
