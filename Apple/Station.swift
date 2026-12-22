import SwiftUI

struct StationScenes:View {
    @ObservedObject var model:HomeModel
    let station:Dev
    @State private var keys:[String] = []
    @State private var editing = false
    private var storage:String { "stationScenes."+station.id }
    private var selected:[Scen] { model.scenarios.filter{ keys.contains($0.id) } }
    private var hidden:Bool { model.badCaps.contains{ $0.hasPrefix(station.id+"|") } }
    private func toggle(_ id:String) {
        if keys.contains(id) { keys.removeAll { $0 == id } }
        else { keys.append(id) }
        ud.set(keys,forKey:storage)
    }
    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            if station.online,let title = station.stationTrack {
                Label(title,systemImage:"music.note").font(.headline)
                if let artist = station.stationArtist { Text(artist).font(.subheadline) }
                Divider()
            }
            if station.online,let quiet = station.stationDND {
                Label(quiet ? "Режим «Не беспокоить» включён" : "Режим «Не беспокоить» выключен",
                      systemImage:quiet ? "moon.fill" : "moon").font(.callout)
                Divider()
            }
            HStack {
                Label("Сценарии Станции",systemImage:"hifispeaker.fill").font(.headline)
                Spacer()
                if !model.scenarios.isEmpty {
                    Button(editing ? "Готово" : (selected.isEmpty ? "Выбрать" : "Изменить")) {
                        editing.toggle()
                    }.buttonStyle(.bordered)
                }
            }
            if editing && !model.scenarios.isEmpty {
                Text("Отметьте сценарии, которые хотите запускать из этой карточки.").font(.caption).foregroundStyle(.secondary)
                ForEach(model.scenarios) { item in
                    Button { toggle(item.id) } label: {
                        Label(item.name,systemImage:keys.contains(item.id) ? "checkmark.circle.fill" : "circle")
                            .frame(maxWidth:.infinity,alignment:.leading).padding(.vertical,5).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            } else if selected.isEmpty {
                Text("Создайте в «Доме с Алисой» сценарий для этой колонки, например «Включить музыку». Затем выберите его здесь.")
                    .font(.subheadline).fixedSize(horizontal:false,vertical:true)
            } else {
                ForEach(selected) { item in
                    Button { model.run(item) } label: {
                        Label(item.name,systemImage:model.ranScenario == item.id ? "checkmark" : "play.fill")
                            .frame(maxWidth:.infinity,alignment:.leading).padding(.vertical,5)
                    }.buttonStyle(.bordered)
                }
            }
            if !model.scenarios.isEmpty {
                Text("При запуске выполняются все действия сценария, в том числе на других устройствах.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Button { model.refresh(); model.pollDevice(station.id) } label: {
                    Label("Обновить",systemImage:"arrow.clockwise")
                }.disabled(model.loading)
                if hidden { Button("Вернуть кнопки"){ model.restoreCaps(station.id) } }
            }.buttonStyle(.bordered)
            if station.online && !station.hasControls {
                Text("Прямые команды зависят от модели Станции и доступа, который предоставляет Яндекс.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            }
        }.card().onChange(of:station.id,initial:true) { _,_ in
            editing = false
            keys = ud.stringArray(forKey:storage) ?? []
        }
    }
}
