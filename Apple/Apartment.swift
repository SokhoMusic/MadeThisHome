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

// Orthographic projection. The camera stays in the front quadrant so the two
// rear walls remain visible. World units are one room per grid square.
struct ApartmentCamera {
    let count:Int
    let size:CGSize
    let angle:Double
    var cols:Int { max(1,Int(ceil(sqrt(Double(count))))) }
    var rows:Int { max(1,(count+cols-1)/cols) }
    var c:Double { cos(angle) }
    var s:Double { sin(angle) }
    var scale:Double {
        let w = Double(cols)*c + Double(rows)*s
        let h = (Double(cols)*s + Double(rows)*c)*0.63 + 0.48
        return min(size.width/(w+0.12),size.height/h)
    }
    func project(_ x:Double,_ y:Double,_ z:Double) -> CGPoint {
        let a = x-Double(cols)/2, b = y-Double(rows)/2
        let u = (a*c-b*s)*scale
        let v = ((a*s+b*c)*0.63-z*0.78+0.10)*scale
        return CGPoint(x:size.width/2+u,y:size.height/2+v)
    }
    func hit(_ p:CGPoint) -> Int? {
        guard scale > 0 else { return nil }
        let u = (p.x-size.width/2)/scale
        let v = ((p.y-size.height/2)/scale-0.10)/0.63
        let x = Int(floor(u*c+v*s+Double(cols)/2))
        let y = Int(floor(v*c-u*s+Double(rows)/2))
        let index = y*cols+x
        return (0..<cols).contains(x) && y >= 0 && index < count ? index : nil
    }
    func paint(_ ctx:inout GraphicsContext,_ rooms:[Room],look:Look,selected:String,heat:Bool) {
        for (i,r) in rooms.enumerated() {
            let x = Double(i%cols), y = Double(i/cols)
            func point(_ a:Double,_ b:Double,_ h:Double = 0) -> CGPoint { project(x+a,y+b,h) }
            func face(_ vertices:[CGPoint],_ color:Color) {
                var path = Path()
                path.addLines(vertices)
                path.closeSubpath()
                ctx.fill(path,with:.color(color))
            }
            func block(_ a:Double,_ b:Double,_ z:Double,_ w:Double,_ d:Double,_ h:Double,_ color:Color) {
                let t = z+h
                let top = [point(a,b,t),point(a+w,b,t),point(a+w,b+d,t),point(a,b+d,t)]
                let front = [top[2],top[3],point(a,b+d,z),point(a+w,b+d,z)]
                let side = [top[1],top[2],point(a+w,b+d,z),point(a+w,b,z)]
                face(front,color); face(front,.black.opacity(0.22))
                face(side,color); face(side,.black.opacity(0.4))
                face(top,color)
            }
            let lamps = r.devices.filter{$0.cat == "light" && $0.online && $0.on == true}
            let air = RoomAir(r)
            let trim = look.color("room:"+r.id) ?? Color(red:0.39,green:0.51,blue:0.69)
            let wall = Color(red:0.68,green:0.74,blue:0.83)
            let floor = Color(red:0.28,green:0.32,blue:0.41)
            block(0.02,0.02,-0.09,0.96,0.96,0.09,heat ? air.tone : floor)
            for k in 1...8 { block(0.03,Double(k)/9,0,0.94,0.006,0.001,.white.opacity(0.1)) }
            block(0.02,0.02,0,0.96,0.035,0.28,wall)
            block(0.02,0.055,0,0.035,0.925,0.28,wall)
            block(0.26,0.056,0.09,0.34,0.01,0.15,.cyan)
            block(0.42,0.067,0.09,0.013,0.01,0.15,.white)
            if !heat {
                let name = r.name.lowercased()
                if name.contains("спаль") || name.contains("детск") {
                    block(0.12,0.12,0,0.48,0.65,0.12,.white)
                    block(0.12,0.34,0.12,0.48,0.43,0.03,trim)
                    for a in [0.16,0.38] { block(a,0.16,0.12,0.18,0.13,0.05,wall) }
                } else if name.contains("кух") {
                    block(0.08,0.07,0,0.84,0.2,0.19,trim)
                    block(0.08,0.27,0,0.19,0.45,0.19,wall)
                    block(0.61,0.1,0.19,0.22,0.13,0.01,.black)
                    block(0.47,0.45,0,0.29,0.27,0.13,.white)
                } else {
                    block(0.21,0.28,0,0.56,0.53,0.01,trim.opacity(0.55))
                    block(0.09,0.17,0,0.24,0.62,0.11,trim)
                    block(0.09,0.17,0.11,0.07,0.62,0.12,trim)
                    block(0.48,0.41,0,0.18,0.3,0.09,wall)
                }
                for (j,lamp) in lamps.prefix(5).enumerated() {
                    let center = point(0.72-0.12*Double(j),0.34+0.10*Double(j),0.2)
                    let level = lamp.ranges.first{$0.instance == "brightness"}?.value ?? 100
                    let radius = scale*0.46
                    let rect = CGRect(x:center.x-radius,y:center.y-radius,width:radius*2,height:radius*2)
                    let tint = lightColor(lamp)
                    let gradient = Gradient(colors:[tint.opacity(0.3+min(1,max(0,level/100))*0.6),.clear])
                    ctx.fill(Path(ellipseIn:rect),with:.radialGradient(gradient,center:center,startRadius:0,endRadius:radius))
                    ctx.fill(Path(ellipseIn:CGRect(x:center.x-3,y:center.y-3,width:6,height:6)),with:.color(.white))
                }
            }
            if selected == r.id {
                var outline = Path()
                outline.addLines([point(0.02,0.02),point(0.98,0.02),point(0.98,0.98),point(0.02,0.98)])
                outline.closeSubpath()
                ctx.stroke(outline,with:.color(.white),lineWidth:2)
            }
            let label = heat ? air.label : "\(i+1)"
            ctx.draw(Text(label).font(.caption.bold()).foregroundColor(.white),at:point(0.70,0.75,0.02))
        }
    }
}

struct ApartmentView:View {
    @ObservedObject var m:HomeModel
    @State var selected = ""
    @State var angle = 0.67
    @State var heat = false
    var body:some View {
        let rooms = m.scopedRooms
        let room = rooms.first{$0.id == selected} ?? rooms.first
        VStack(alignment:.leading,spacing:10) {
            HStack {
                Text("Схема квартиры").font(.headline)
                Spacer()
                Toggle("Температура",isOn:$heat).toggleStyle(.switch).font(.caption)
            }
            GeometryReader { geo in
                let camera = ApartmentCamera(count:rooms.count,size:geo.size,angle:angle)
                Canvas { ctx,_ in camera.paint(&ctx,rooms,look:m.look,selected:room?.id ?? "",heat:heat) }
                    .contentShape(Rectangle()).onTapGesture { p in
                        if let i = camera.hit(p) { selected = rooms[i].id }
                    }
            }.frame(height:min(480,260+CGFloat(rooms.count)*12))
                .background(Color(red:0.068,green:0.089,blue:0.155),in:RoundedRectangle(cornerRadius:24))
            HStack {
                Image(systemName:"rotate.3d")
                Slider(value:$angle,in:0.08...1.49).accessibilityLabel("Повернуть квартиру")
                Button("Сбросить"){ angle = 0.67 }.font(.caption)
            }
            Text("Расположение условное. Нажмите на пол комнаты или выберите её ниже.").font(.caption).foregroundStyle(.secondary)
            ScrollView(.horizontal,showsIndicators:false) {
                HStack {
                    ForEach(rooms.indices,id:\.self) { i in
                        let r = rooms[i]
                        Button { selected = r.id } label: {
                            Text("\(i+1) · \(r.name)").font(.caption.bold()).padding(10)
                                .background(room?.id == r.id ? purple : Color.gray.opacity(0.14),in:Capsule())
                                .foregroundStyle(room?.id == r.id ? Color.white : Color.primary)
                        }.buttonStyle(.plain)
                    }
                }
            }
            if let room {
                let lamps = room.devices.filter{$0.cat == "light"}
                Text(room.name).font(.title3.bold())
                if heat {
                    Text("Температура · " + RoomAir(room).label).font(.headline)
                    ForEach(RoomAir(room).tips,id:\.self) { Text($0).font(.caption) }
                }
                if lamps.isEmpty { Text("Освещения в комнате нет").foregroundStyle(.secondary) }
                LazyVGrid(columns:deviceColumns,spacing:10) {
                    ForEach(lamps) { d in Tile(d:d,m:m) }
                }
            }
        }
    }
}
