import SwiftUI

enum UsageWindow {
    static func period(_ date:Date) -> String {
        switch Calendar.current.component(.hour,from:date) {
        case 6..<12: return "Утро"
        case 12..<18: return "День"
        case 18..<23: return "Вечер"
        default: return "Ночь"
        }
    }
    static func trim(_ data:[String:[Double]], at date:Date) -> [String:[Double]] {
        let now = date.timeIntervalSince1970
        return data.compactMapValues { times in
            let active = times.filter { (now-28*86400...now).contains($0) }
            return active.isEmpty ? nil : active
        }
    }
    static func record(_ id:String, in data:inout [String:[Double]], at date:Date) {
        data = trim(data,at:date)
        let now = date.timeIntervalSince1970
        if let last = data[id]?.last, now-last < 30 { return }
        data[id,default:[]].append(now)
    }
    static func top(_ devices:[Dev], pinned:[String], data:[String:[Double]], at date:Date) -> [Dev] {
        let slot = period(date)
        let valid = trim(data,at:date)
        var ranked:[(device:Dev,count:Int,last:Double)] = []
        for d in devices where d.online && !pinned.contains(d.id) {
            guard let times = valid[d.id] else { continue }
            let matches = times.filter { period(Date(timeIntervalSince1970:$0)) == slot }
            if matches.count >= 2 { ranked.append((d,matches.count,matches.last ?? 0)) }
        }
        ranked.sort { $0.count == $1.count ? $0.last > $1.last : $0.count > $1.count }
        return ranked.prefix(4).map { $0.device }
    }
}

extension Dev {
    var healthWarning:String? {
        var issues:[String] = []
        if !online { issues.append("Нет связи") }
        if let level = props.first(where:{ $0.instance == "battery_level" && (0...20).contains($0.value) }) {
            issues.append("Заряд " + String(Int(level.value.rounded())) + "%")
        } else if batteryLow { issues.append("Низкий заряд") }
        return issues.isEmpty ? nil : issues.joined(separator:" · ")
    }
}

struct SmartShelf:View {
    @ObservedObject var m:HomeModel
    var body:some View {
        TimelineView(.periodic(from:.now,by:60)) { context in
            let devices = UsageWindow.top(m.allDevices,pinned:m.favs,data:m.recentUses,at:context.date)
            if !devices.isEmpty {
                VStack(alignment:.leading,spacing:10) {
                    Label("Умное избранное · " + UsageWindow.period(context.date),systemImage:"sparkles").font(.headline)
                    LazyVGrid(columns:deviceColumns,spacing:10) {
                        ForEach(devices) { d in Tile(d:d,m:m,ctx:"smart") }
                    }
                }
            }
        }
    }
}

struct DeviceHealth:View {
    let rooms:[Room]
    var open:((Dev)->Void)? = nil
    var body:some View {
        let alerts = rooms.flatMap { $0.devices }.filter { $0.healthWarning != nil }
        VStack(alignment:.leading,spacing:12) {
            Label("Диагностика",systemImage:"stethoscope").font(.headline)
            if alerts.isEmpty {
                Text("По доступным данным проблем со связью и зарядом нет.").foregroundStyle(.secondary)
            }
            ForEach(alerts) { d in
                Button { open?(d) } label:{
                    HStack {
                        Image(systemName:d.online ? "battery.25" : "wifi.slash").foregroundStyle(.orange)
                        VStack(alignment:.leading) {
                            Text(d.name).fontWeight(.medium)
                            let room = rooms.first { $0.devices.contains(where:{ $0.id == d.id }) }?.name ?? ""
                            Text([room,d.healthWarning ?? ""].filter{ !$0.isEmpty }.joined(separator:" · ")).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if open != nil { Image(systemName:"chevron.right").font(.caption) }
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain).disabled(open == nil)
            }
        }.frame(maxWidth:.infinity,alignment:.leading).padding().card()
    }
}

// No account, API client or persistent storage is used by this view.
struct DemoHome:View {
    let exit:()->Void
    @State private var brightness = 72.0
    @State private var socket = false
    @State private var bedroom = true
    @State private var room = 0
    private var rooms:[Room] {
        var sensor = Dev(raw:["id":"demo-air","name":"Датчик климата","type":"devices.types.sensor.climate"])
        sensor.props = [Prop(instance:"temperature",value:22.5),Prop(instance:"humidity",value:43),Prop(instance:"battery_level",value:14)]
        let plug = Dev(raw:["id":"demo-plug","name":"Розетка у окна","type":"devices.types.socket","state":"offline"])
        return [Room(id:"day",name:"Гостиная",devices:[sensor]),Room(id:"night",name:"Спальня",devices:[plug])]
    }

    private func control(_ name:String,_ symbol:String,_ enabled:Bool,_ action:@escaping ()->Void) -> some View {
        Button(action:action) {
            VStack(alignment:.leading,spacing:8) {
                Image(systemName:symbol).font(.title2).foregroundColor(enabled ? lampYellow : .secondary)
                Text(name).font(.headline)
                Text(enabled ? "Включено" : "Выключено").font(.caption).foregroundStyle(.secondary)
            }.frame(maxWidth:.infinity,alignment:.leading).padding().card()
        }.buttonStyle(.plain)
    }

    var body:some View {
        VStack {
            HStack {
                Label("Деморежим",systemImage:"house.fill").font(.headline)
                Spacer()
                Button("Выйти",action:exit).buttonStyle(.bordered)
            }.padding(.horizontal)
            ScrollView {
                VStack(alignment:.leading,spacing:16) {
                    Text("Это пример дома. Попробуйте изменить свет или запустить сценарий. При выходе всё сбросится.").font(.callout).foregroundStyle(.secondary)
                    Picker("Комната",selection:$room) {
                        Text("Гостиная").tag(0)
                        Text("Спальня").tag(1)
                    }.pickerStyle(.segmented)
                    LazyVGrid(columns:deviceColumns,spacing:10) {
                        if room == 0 {
                            control("Лампа","lamp.table.fill",brightness > 0) { brightness = brightness > 0 ? 0 : 72 }
                            control("Розетка","powerplug.fill",socket) { socket.toggle() }
                        } else {
                            control("Ночник","moon.stars.fill",bedroom) { bedroom.toggle() }
                        }
                    }
                    if room == 0 {
                        Text("Яркость лампы · " + String(Int(brightness)) + "%")
                        Slider(value:$brightness,in:0...100,step:1).accessibilityLabel("Яркость лампы")
                    }
                    Text("Сценарии").font(.headline)
                    HStack {
                        Button("Вечер") { brightness = 36; bedroom = true; socket = true }
                        Button("Всё выключить") { brightness = 0; bedroom = false; socket = false }
                    }.buttonStyle(.bordered)
                    ClimateMap(rooms:rooms)
                    DeviceHealth(rooms:rooms)
                }.padding()
            }
        }.padding(.top,10)
    }
}
