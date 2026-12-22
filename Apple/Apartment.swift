import SwiftUI

struct RoomAir {
    let temperature,humidity,carbon:Double?
    init(_ room:Room, now:Date = Date()) {
        let sensors = room.devices.filter {
            $0.online && !$0.isKettle && ["sensor","climate","other"].contains($0.cat)
        }
        func mean(_ key:String,_ valid:ClosedRange<Double>) -> Double? {
            Comfort.mean(sensors.compactMap { device in
                device.props.first { p in
                    p.instance == key && valid.contains(p.value) &&
                    (p.updated == 0 || (-300...3600).contains(now.timeIntervalSince1970-p.updated))
                }?.value
            })
        }
        temperature = mean("temperature",-50...65)
        humidity = mean("humidity",0...100)
        carbon = mean("co2_level",1...100000)
    }
    var tips:[String] {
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
        VStack(alignment:.leading,spacing:10) {
            Label("Тепловая карта",systemImage:"thermometer.medium").font(.headline)
            LazyVGrid(columns:[GridItem(.adaptive(minimum:124))],spacing:7) {
                ForEach(rooms) { r in
                    let air = RoomAir(r)
                    VStack(alignment:.leading,spacing:5) {
                        Text(r.name).font(.caption.bold()).lineLimit(1)
                        Text(air.label).font(.title2.bold()).monospacedDigit()
                    }.padding(12).frame(maxWidth:.infinity,alignment:.leading)
                        .background(LinearGradient(colors:[air.tone.opacity(0.52),air.tone.opacity(0.12)],startPoint:.topLeading,endPoint:.bottomTrailing),in:RoundedRectangle(cornerRadius:16))
                }
            }
            Text("Синий — ниже 18°, голубой — до 21°, бирюзовый — до 25°, оранжевый — до 28°, красный — от 28°. Серый — нет данных.").font(.caption2).foregroundStyle(.secondary)
            ForEach(rooms) { room in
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
        }.card()
    }
}
