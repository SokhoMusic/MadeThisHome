import SwiftUI
import PhotosUI
import ImageIO
import UniformTypeIdentifiers
#if os(macOS)
import AppKit
import Security
#else
import UIKit
#endif

struct Look: Codable, Equatable {
    var theme = "Системная"
    var glass = true
    var haptics = true
    var height: Double = 152
    var symbols = [String:String]()
    var colors = [String:Int]()
    var sizes = [String:Double]()
    var positions = [String:[String]]()
    var tariff = 0.0
    var scheme: ColorScheme? {
        switch theme {
        case "Светлая": return .light
        case "Тёмная","OLED": return .dark
        default:return nil
        }
    }
    static let palette: [Color] = [.purple,.blue,.cyan,.teal,.green,.yellow,.orange,.red,.pink]
    static let names = ["Фиолетовый","Синий","Голубой","Бирюзовый","Зелёный","Жёлтый","Оранжевый","Красный","Розовый"]
    static let icons = ["lightbulb.fill","lamp.desk.fill","lamp.floor.fill","sun.max.fill","moon.stars.fill","powerplug.fill","fan.fill","flame.fill","drop.fill","thermometer.medium","tv.fill","hifispeaker.fill","washer.fill","bed.double.fill","sofa.fill","leaf.fill","star.fill","bolt.fill"]
    static func load() -> Self {
        guard let data = ud.data(forKey:"look"),let v = try? JSONDecoder().decode(Self.self,from:data) else { return Self() }
        return v
    }
    func color(_ id:String) -> Color? {
        guard let n = colors[id],Self.palette.indices.contains(n) else { return nil }
        return Self.palette[n]
    }
}

final class CloudPreferences {
    static let shared = CloudPreferences()
    weak var model: HomeModel?
    lazy var cloud = NSUbiquitousKeyValueStore.default
    var supported:Bool {
        #if os(macOS)
        guard let task = SecTaskCreateFromSelf(nil) else { return false }
        return SecTaskCopyValueForEntitlement(task,"com.apple.developer.ubiquity-kvstore-identifier" as CFString,nil) != nil
        #else
        return true
        #endif
    }
    let key = "home.preferences.v1"
    var importing = false
    var observer: NSObjectProtocol?
    struct Snapshot: Codable,Equatable {
        var look: Look
        var favorites, rooms: [String]
        var offline, sound, updates: Bool
    }
    func start(_ m:HomeModel) {
        model = m
        guard supported else {
            m.cloudNote = "Для iCloud подпишите Mac-приложение с правом Key-Value Storage."
            return
        }
        guard m.syncCloud else { return }
        if observer == nil {
            observer = NotificationCenter.default.addObserver(forName:NSUbiquitousKeyValueStore.didChangeExternallyNotification,object:cloud,queue:.main) { [weak self] _ in self?.receive() }
        }
        _ = cloud.synchronize()
        if cloud.data(forKey:key) != nil { receive() }
        else { save() }
    }
    func save() {
        guard let m = model,m.syncCloud,supported,!importing else { return }
        let snap = Snapshot(look:m.look,favorites:m.favs,rooms:m.roomOrder,offline:m.showOffline,sound:m.doneSound,updates:m.autoUpdateCheck)
        guard let data = try? JSONEncoder().encode(snap),data.count < 900000 else { m.cloudNote = "Настройки превышают лимит iCloud";return }
        cloud.set(data,forKey:key)
        m.cloudNote = cloud.synchronize() ? "Синхронизация запрошена" : "Проверьте iCloud и права подписи"
    }
    func receive() {
        guard let m = model,m.syncCloud,let data = cloud.data(forKey:key),
              let snap = try? JSONDecoder().decode(Snapshot.self,from:data) else { return }
        importing = true
        defer { importing = false }
        m.look = snap.look
        m.favs = snap.favorites
        m.roomOrder = snap.rooms
        m.rooms = m.ordered(m.rooms)
        m.showOffline = snap.offline
        m.doneSound = snap.sound
        m.autoUpdateCheck = snap.updates
        m.cloudNote = "Получены настройки из iCloud"
    }
}

extension HomeModel {
    func reorder(_ source:String,onto d:Dev,favorite:Bool) -> Bool {
        guard source.hasPrefix("made-home:"), let target = device(d.id) else { return false }
        let id = String(source.dropFirst("made-home:".count))
        guard id != d.id,let origin = device(id) else { return false }
        var ids: [String]
        if favorite { ids = favs }
        else {
            guard origin.roomID == target.roomID,let room = visibleRooms.first(where:{ $0.devices.contains(where: { $0.id == d.id }) }) else { return false }
            ids = rooms.first(where:{ $0.id == room.id })?.devices.map(\.id) ?? []
            ids = sortedIDs(ids,room:room.id)
        }
        guard let old = ids.firstIndex(of:id),let new = ids.firstIndex(of:d.id) else { return false }
        ids.remove(at:old)
        ids.insert(id,at:new)
        withAnimation(.easeInOut(duration:0.23)) {
            if favorite { favs = ids }
            else if let room = rooms.first(where:{ $0.devices.contains(where: { $0.id == d.id }) }) { look.positions[room.id] = ids }
        }
        return true
    }
    func sortedIDs(_ ids:[String],room:String) -> [String] {
        let saved = look.positions[room] ?? []
        return saved.filter(ids.contains) + ids.filter { !saved.contains($0) }
    }
}

struct StyleMenu: View {
    @ObservedObject var model: HomeModel
    let id:String
    var body: some View {
        Menu("Значок") {
            Button("По умолчанию") { model.look.symbols[id] = nil }
            ForEach(Look.icons,id:\.self) { symbol in
                Button { model.look.symbols[id] = symbol } label: { Image(systemName:symbol) }
            }
        }
        Menu("Цвет плитки") {
            Button("Автоматически") { model.look.colors[id] = nil }
            ForEach(Look.names.indices,id:\.self) { i in
                Button(Look.names[i]) { model.look.colors[id] = i }
            }
        }
        Menu("Размер плитки") {
            Button("Общий размер") { model.look.sizes[id] = nil }
            Button("Компактная") { model.look.sizes[id] = 138 }
            Button("Обычная") { model.look.sizes[id] = 152 }
            Button("Крупная") { model.look.sizes[id] = 192 }
        }
    }
}

struct TileSurface: View {
    let glass:Bool
    let hot:Bool
    var body: some View {
        let shape = RoundedRectangle(cornerRadius:20,style:.continuous)
        if glass {
            if #available(iOS 26.0,macOS 26.0,*) {
                shape.fill(Color.primary.opacity(hot ? 0.09 : 0.025)).glassEffect(.regular,in:shape)
            } else { shape.fill(.ultraThinMaterial) }
        } else { shape.fill(hot ? tileHover : tileBG) }
    }
}

struct RoomPhoto: ViewModifier {
    let id:String
    @State var selection: PhotosPickerItem?
    @State var photo: CGImage?
    @State var failed = false
    var file:URL {
        let dir = FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("RoomPhotos")
        try? FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
        return dir.appendingPathComponent(Data(id.utf8).base64EncodedString().replacingOccurrences(of:"/",with:"_")+".jpg")
    }
    static func thumbnail(_ data:Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData,nil) else { return nil }
        let opts:[CFString:Any] = [kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceCreateThumbnailWithTransform:true,kCGImageSourceThumbnailMaxPixelSize:1500]
        return CGImageSourceCreateThumbnailAtIndex(source,0,opts as CFDictionary)
    }
    func body(content:Content) -> some View {
        content.padding(photo == nil ? 0 : 10)
            .background {
                if let photo {
                    GeometryReader { geo in
                        Image(decorative:photo,scale:1).resizable().scaledToFill()
                            .frame(width:geo.size.width,height:geo.size.height)
                            .overlay(pageBG.opacity(0.38)).clipped()
                    }.clipShape(RoundedRectangle(cornerRadius:24))
                }
            }
            .overlay(alignment:.topTrailing) {
                HStack(spacing:4) {
                    if photo != nil {
                        Button { try? FileManager.default.removeItem(at:file); photo = nil } label: { Image(systemName:"xmark.circle.fill") }.accessibilityLabel("Убрать фото")
                    }
                    PhotosPicker(selection:$selection,matching:.images) { Image(systemName:"photo").padding(5) }.accessibilityLabel("Фото комнаты")
                }.buttonStyle(.plain).foregroundStyle(.secondary).padding(photo == nil ? 0 : 8)
            }
            .task(id:id) { if let d = try? Data(contentsOf:file) { photo = Self.thumbnail(d) } }
            .onChange(of:selection) { _,item in
                guard let item else { return }
                Task {
                    defer { selection = nil }
                    guard let d = try? await item.loadTransferable(type:Data.self),let image = Self.thumbnail(d),
                          let writer = CGImageDestinationCreateWithURL(file as CFURL,UTType.jpeg.identifier as CFString,1,nil) else { failed = true;return }
                    CGImageDestinationAddImage(writer,image,nil)
                    if CGImageDestinationFinalize(writer) { photo = image } else { failed = true }
                }
            }.alert("Не удалось сохранить фото",isPresented:$failed) { Button("OK") {} }
    }
}

struct Extras: View {
    @ObservedObject var m:HomeModel
    @State var problem = ""
    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            Label("Оформление",systemImage:"paintpalette.fill").font(.headline)
            Picker("Тема",selection:$m.look.theme) {
                ForEach(["Системная","Светлая","Тёмная","OLED"],id:\.self) { Text($0) }
            }
            Toggle("Liquid Glass",isOn:$m.look.glass)
            HStack {
                Text("Высота плиток")
                Slider(value:$m.look.height,in:138...200,step:2)
                Text("\(Int(m.look.height))").monospacedDigit()
            }
            Text("Удерживайте плитку для выбора значка, цвета и размера. Перетащите её на другую плитку в той же комнате или в избранном.").font(.caption).foregroundStyle(.secondary)
            #if os(iOS)
            Toggle("Тактильный отклик",isOn:$m.look.haptics)
            if UIApplication.shared.supportsAlternateIcons {
                HStack {
                    Text("Иконка")
                    Spacer()
                    Button("Сирень") { icon(nil) }
                    Button("Полночь") { icon("Midnight") }
                }
            }
            if !problem.isEmpty { Text(problem).font(.caption) }
            Divider()
            AwaySettings(model:m)
            #else
            DesktopSettings(model:m)
            #endif
            Divider()
            Toggle("Синхронизация через iCloud",isOn:$m.syncCloud)
            Text(m.syncCloud ? m.cloudNote : "Избранное, оформление, тариф, порядок комнат и плиток. Фото, адрес и история остаются на устройстве.").font(.caption).foregroundStyle(.secondary)
            DisclosureGroup("Виджеты и команды") {
                Text(HomeSnapshot.store == nil ? "Для виджета добавьте App Group в подпись приложения и расширения." : (QuickAccess.sharedToken() == nil ? "Для кнопок нужен общий доступ к связке ключей." : "Общий доступ настроен. Выберите объекты в меню изменения виджета."))
                Text("В «Командах» добавьте «Управлять домом», выберите объект и действие. Название команды станет фразой для Siri.")
            }.font(.caption)
        }.toggleStyle(.switch).card()
    }
    #if os(iOS)
    func icon(_ name:String?) {
        UIApplication.shared.setAlternateIconName(name) { error in
            DispatchQueue.main.async { problem = error?.localizedDescription ?? "" }
        }
    }
    #endif
}
