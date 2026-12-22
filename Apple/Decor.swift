import SwiftUI
#if os(macOS)
import AppKit
#endif

struct DevicePulse:ViewModifier {
    let active:Bool
    @Environment(\.accessibilityReduceMotion) var reduced
    func body(content:Content) -> some View {
        content.phaseAnimator(active && !reduced ? [false,true] : [false]) { view,phase in
            view.scaleEffect(phase && active && !reduced ? 1.07 : 1)
        } animation: { _ in .easeInOut(duration:1.25) }
    }
}

struct FloatingFavorites:View {
    @ObservedObject var m:HomeModel
    @AppStorage("dock.enabled") var enabled = true
    var body:some View {
        let devices = m.favDevices
        let scenes = m.favScenes
        if enabled && (!devices.isEmpty || !scenes.isEmpty) {
            HStack(spacing:8) {
                Image(systemName:"star.fill").foregroundStyle(.orange).accessibilityLabel("Избранное")
                ScrollView(.horizontal,showsIndicators:false) {
                    HStack(spacing:6) {
                        ForEach(m.favs,id:\.self) { key in
                            if let d = devices.first(where:{$0.id == key}) {
                                Button { m.openDetail(key) } label: {
                                    Label(d.name,systemImage:m.look.symbols[key] ?? d.symbol)
                                        .padding(.horizontal,12).frame(height:40)
                                        .background(d.online && d.on == true ? Color.orange.opacity(0.25) : Color.gray.opacity(0.1),in:Capsule())
                                }
                            } else if let s = scenes.first(where:{"scene:"+$0.id == key}) {
                                Button { m.run(s) } label: {
                                    Label(s.name,systemImage:m.ranScenario == s.id ? "checkmark" : "play.fill")
                                        .padding(.horizontal,12).frame(height:40).background(purple.opacity(0.14),in:Capsule())
                                }
                            }
                        }
                    }.font(.caption.bold()).buttonStyle(.plain)
                }
            }.padding(.horizontal,12).padding(.vertical,6)
                .background { TileSurface(glass:m.look.glass,hot:false).shadow(color:.black.opacity(0.13),radius:9,y:4) }
                .padding(.horizontal,14).padding(.bottom,5)
        }
    }
}

struct LightStudio:View {
    @ObservedObject var m:HomeModel
    let d:Dev
    let close:()->Void
    var body:some View {
        let active = d.online && d.on == true
        let tint = lightColor(d)
        let level = d.ranges.first{$0.instance == "brightness"}?.value ?? 100
        VStack {
            HStack {
                Button(action:close){ Label("Готово",systemImage:"xmark.circle.fill") }.buttonStyle(.plain)
                Spacer()
                Text(m.roomName(d)).font(.caption.bold())
            }.padding(18)
            ScrollView {
                VStack(spacing:18) {
                    Text(d.name).font(.largeTitle.bold()).multilineTextAlignment(.center)
                    if d.online,let on = d.on {
                        Button { m.setOn(d.id,!on) } label: {
                            Image(systemName:on ? "lightbulb.fill" : "lightbulb.slash")
                                .font(.system(size:72)).foregroundStyle(active ? tint : Color.gray)
                                .frame(width:164,height:164).background(.thinMaterial,in:Circle())
                                .shadow(color:active ? tint.opacity(0.55) : .clear,radius:36)
                        }.buttonStyle(.plain).accessibilityLabel(on ? "Выключить" : "Включить")
                        Text(on ? "Свет включён" : "Свет выключен").font(.headline)
                    } else if !d.online { Text("Не в сети") }
                    DeviceControls(d:d,m:m)
                }.padding(20).frame(maxWidth:620).frame(maxWidth:.infinity)
            }
        }.frame(maxWidth:.infinity,maxHeight:.infinity)
            .background(RadialGradient(colors:[active ? tint.opacity(0.14+max(0,min(1,level/100))*0.46) : .clear,pageBG],center:.top,startRadius:20,endRadius:620))
            .background(pageBG).animation(.easeInOut(duration:0.35),value:active)
    }
}

struct HomePage:View {
    @ObservedObject var m:HomeModel
    @ObservedObject var sky = Sky.shared
    @AppStorage("home.3d") var three = false
    var body:some View {
        VStack(spacing:8) {
            HStack {
                Picker("Режим",selection:$three) {
                    Text("Обычный").tag(false)
                    Text("3D").tag(true)
                }.labelsHidden().pickerStyle(.segmented).frame(maxWidth:330)
                if let f = sky.fresh {
                    Label("\(Int(f.current.temperature_2m.rounded()))°",systemImage:f.symbol).font(.caption.bold())
                }
            }.padding(.horizontal,16)
            if three {
                ScrollView { ApartmentView(m:m).padding(16).padding(.bottom,135) }
            } else { DevicesPage(m:m) }
        }
    }
}

struct RoomColors:View {
    @ObservedObject var m:HomeModel
    let id:String
    var body:some View {
        Menu("Цвет комнаты") {
            Button("Сбросить"){ m.look.colors["room:"+id] = nil }
            ForEach(Look.names.indices,id:\.self) { i in
                Button(Look.names[i]){ m.look.colors["room:"+id] = i }
            }
        }
    }
}
