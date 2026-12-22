import SwiftUI

struct RoomAir {
    let temperature,humidity,carbon:Double?
    let stale:Bool
    let names:[String]
    var hasValues:Bool { temperature != nil || humidity != nil || carbon != nil }
    init(_ room:Room, now:Date = Date()) {
        var readings = [String:[Double]]()
        var old = false
        var sources = [String]()
        let valid:[String:ClosedRange<Double>] = ["temperature":-50...65,"humidity":0...100,"co2_level":1...100000]
        for device in room.devices where device.roomSensor {
            var included = false
            for prop in device.props {
                guard let range = valid[prop.instance],range.contains(prop.value) else { continue }
                if !device.online || (prop.updated > 0 && !(-300...3600).contains(now.timeIntervalSince1970-prop.updated)) { old = true }
                readings[prop.instance,default:[]].append(prop.value)
                included = true
            }
            if included { sources.append(device.name) }
        }
        names = sources
        stale = old
        temperature = Comfort.mean(readings["temperature"] ?? [])
        humidity = Comfort.mean(readings["humidity"] ?? [])
        carbon = Comfort.mean(readings["co2_level"] ?? [])
    }
    var tips:[String] {
        if stale { return [] }
        var result:[String] = []
        if let c = carbon,c >= 1000 { result.append("CO₂ \(Int(c)) ppm · Проветрите комнату") }
        if let h = humidity {
            if h < 35 { result.append("Влажность \(Int(h))% · \(result.isEmpty ? "Включите увлажнитель" : "После проветривания проверьте влажность")") }
            if h > 65 { result.append("Влажность \(Int(h))% · Проверьте вентиляцию") }
        }
        return result
    }
    var label:String { temperature.map{String(format:"%.1f°",$0)} ?? "—" }
    var tone:Color {
        guard let t = temperature else { return .gray }
        switch t {
        case ..<18: return .blue
        case ..<21: return .cyan
        case ..<25: return .teal
        case ..<28: return .orange
        default:return .red
        }
    }
}

struct ClimateMap:View {
    let rooms:[Room]
    var body:some View {
        let visible = rooms.filter { RoomAir($0).hasValues }
        if !visible.isEmpty { VStack(alignment:.leading,spacing:10) {
            Label("Тепловая карта",systemImage:"thermometer.medium").font(.headline)
            LazyVGrid(columns:[GridItem(.adaptive(minimum:124))],spacing:7) {
                ForEach(visible) { r in
                    let air = RoomAir(r)
                    VStack(alignment:.leading,spacing:5) {
                        Text(r.name).font(.caption.bold()).lineLimit(1)
                        if air.temperature != nil { Text(air.label).font(.title2.bold()).monospacedDigit() }
                        if let h = air.humidity { Label(String(format:"%.0f%%",h),systemImage:"humidity").font(.subheadline) }
                        if let c = air.carbon { Text("CO₂ · " + String(Int(c)) + " ppm").font(.caption) }
                        Text(air.names.joined(separator:", ")).font(.caption2).foregroundStyle(.secondary)
                        if air.stale { Label("Есть старые данные",systemImage:"clock").font(.caption2) }
                    }.padding(12).frame(maxWidth:.infinity,alignment:.leading)
                        .background(LinearGradient(colors:[air.tone.opacity(0.52),air.tone.opacity(0.12)],startPoint:.topLeading,endPoint:.bottomTrailing),in:RoundedRectangle(cornerRadius:16))
                }
            }
            Text("Синий — ниже 18°, голубой — до 21°, бирюзовый — до 25°, оранжевый — до 28°, красный — от 28°. Серый — есть другие показания без температуры.").font(.caption2).foregroundStyle(.secondary)
            ForEach(visible) { room in
                let air = RoomAir(room)
                if !air.tips.isEmpty {
                    Divider()
                    Text(room.name).font(.subheadline.bold())
                    ForEach(air.tips,id:\.self) { tip in
                        Label(tip,systemImage:"leaf.fill").font(.caption).fixedSize(horizontal:false,vertical:true)
                    }
                }
            }
            Text("Подсказки появляются при CO₂ от 1000 ppm или влажности вне 35–65%. Используем среднее по доступным датчикам комнаты.").font(.caption).foregroundStyle(.secondary)
        }.card() }
    }
}
