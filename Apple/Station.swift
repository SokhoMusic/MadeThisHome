import SwiftUI

struct StationScenes:View {
    @ObservedObject var model:HomeModel
    let station:Dev
    @State private var keys:[String] = []
    private var storage:String { "stationScenes."+station.id }
    var body:some View {
        if !model.scenarios.isEmpty {
            VStack(alignment:.leading,spacing:10) {
                HStack {
                    Label("Сценарии для Станции",systemImage:"hifispeaker.fill").font(.headline)
                    Spacer()
                    Menu {
                        ForEach(model.scenarios) { item in
                            Button {
                                if keys.contains(item.id) { keys.removeAll { $0 == item.id } }
                                else { keys.append(item.id) }
                                ud.set(keys,forKey:storage)
                            } label: {
                                Label(item.name,systemImage:keys.contains(item.id) ? "checkmark.circle.fill" : "circle")
                            }
                        }
                    } label: { Image(systemName:"plus.circle").font(.title3) }
                    .accessibilityLabel("Выбрать сценарии")
                }
                let selected = model.scenarios.filter{ keys.contains($0.id) }
                if selected.isEmpty {
                    Text("Выберите готовый сценарий из «Дома с Алисой». При запуске выполняются все его действия.").font(.caption).foregroundStyle(.secondary)
                } else {
                    ForEach(selected) { item in
                        Button { model.run(item) } label: {
                            Label(item.name,systemImage:model.ranScenario == item.id ? "checkmark" : "play.fill")
                        }.buttonStyle(.bordered)
                    }
                }
            }.card().onChange(of:station.id,initial:true) { _,_ in keys = ud.stringArray(forKey:storage) ?? [] }
        }
    }
}
