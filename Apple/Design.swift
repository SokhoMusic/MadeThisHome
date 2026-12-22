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
    var symbols = [String:String]()
    var colors = [String:Int]()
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
    var cover = false
    var roomName = ""
    @State private var backgroundChoice = "off"
    @State private var blurAmount = 0.0
    @State private var editing = false
    var setting:String { "roomBackdrop."+id }
    var blurKey:String { "roomBlur."+id }
    var showPhoto:Bool { photo != nil && (cover || backgroundChoice == "photo") }
    var seasonal:Bool { !cover && (backgroundChoice == "auto" || Int(backgroundChoice) != nil) }
    var interior:Interior { Int(backgroundChoice).flatMap(Interior.init(rawValue:)) ?? Interior.match(roomName) }
    func choose(_ key:String) {
        backgroundChoice = key
        ud.set(key,forKey:setting)
    }
    func removePhoto() {
        do {
            try FileManager.default.removeItem(at:file)
            photo = nil
            if !cover && backgroundChoice == "photo" { choose("off") }
        } catch { failed = true }
    }
    @ViewBuilder private var backdrop:some View {
        if showPhoto, let photo {
            GeometryReader { geo in
                Image(decorative:photo,scale:1).resizable().scaledToFill()
                    .frame(width:geo.size.width,height:geo.size.height)
                    .clipped().blur(radius:cover ? 0 : blurAmount,opaque:true)
                    .overlay(pageBG.opacity(cover ? 0.60 : 0.38))
            }.clipShape(RoundedRectangle(cornerRadius:24))
        } else if seasonal {
            InteriorBackground(room:interior,blurAmount:blurAmount)
        }
    }
    private func choice(_ key:String, _ title:String) -> some View {
        let selected = backgroundChoice == key
        return Button { choose(key) } label: {
            HStack(spacing:6) {
                Image(systemName:selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                Text(title).font(.subheadline).multilineTextAlignment(.leading)
                Spacer(minLength:0)
            }
            .padding(.horizontal,10).frame(maxWidth:.infinity,minHeight:44)
            .background((selected ? Color.accentColor : Color.secondary).opacity(selected ? 0.16 : 0.08),
                        in:RoundedRectangle(cornerRadius:12))
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var options:some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {
                Text("Фон комнаты").font(.headline)
                Spacer()
                Button("Готово") { editing = false }
            }
            ScrollView {
                VStack(alignment:.leading,spacing:12) {
                    LazyVGrid(columns:[GridItem(.adaptive(minimum:130),spacing:8)],spacing:8) {
                        choice("off","Без фона")
                        choice("auto","Авто · " + Interior.match(roomName).title)
                        ForEach(Interior.allCases,id:\.rawValue) { item in
                            choice(String(item.rawValue),item.title)
                        }
                        if photo != nil { choice("photo","Своё фото") }
                    }
                    if seasonal || showPhoto {
                        backdrop.frame(height:116).allowsHitTesting(false).accessibilityHidden(true)
                        HStack {
                            Text("Размытие")
                            Spacer()
                            Text(String(Int(blurAmount * 5)) + "%").monospacedDigit()
                        }
                        Slider(value:$blurAmount,in:0...20,step:1).accessibilityLabel("Размытие фона")
                            .accessibilityValue(String(Int(blurAmount * 5)) + "%")
                            .onChange(of:blurAmount) { _,value in ud.set(value,forKey:blurKey) }
                    }
                    PhotosPicker(selection:$selection,matching:.images) {
                        Label(photo == nil ? "Выбрать фото" : "Заменить фото",systemImage:"photo")
                    }
                    if photo != nil {
                        Button("Удалить своё фото",role:.destructive) { removePhoto() }
                    }
                }
            }
        }.padding()
        #if os(macOS)
        .frame(width:380,height:570)
        #endif
    }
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
        content.padding((showPhoto || seasonal) && !cover ? 10 : 0)
            .background { backdrop.allowsHitTesting(false).accessibilityHidden(true) }
            .overlay(alignment:.topTrailing) {
                HStack(spacing:4) {
                    if cover {
                        if photo != nil {
                            Button(action:removePhoto) { Image(systemName:"xmark.circle.fill") }.accessibilityLabel("Убрать фото")
                        }
                        PhotosPicker(selection:$selection,matching:.images) { Image(systemName:"photo").padding(5) }.accessibilityLabel("Обложка сценария")
                    } else {
                        Button { editing = true } label: {
                            Image(systemName:"photo").frame(width:40,height:40).contentShape(Rectangle())
                        }
                        .accessibilityLabel("Фон и размытие комнаты")
                        #if os(iOS)
                        .sheet(isPresented:$editing) {
                            options.buttonStyle(.automatic).foregroundStyle(.primary)
                                .presentationDragIndicator(.visible)
                        }
                        #else
                        .popover(isPresented:$editing) {
                            options.buttonStyle(.automatic).foregroundStyle(.primary)
                        }
                        #endif
                    }
                }.buttonStyle(.plain).foregroundStyle(.secondary).padding(4).background(.thinMaterial,in:Capsule()).padding(2)
            }
            .task(id:id) {
                photo = (try? Data(contentsOf:file)).flatMap(Self.thumbnail)
                blurAmount = min(20,max(0,ud.double(forKey:blurKey)))
                let saved = ud.string(forKey:setting)
                if let saved, saved == "off" || saved == "auto" || Int(saved).flatMap(Interior.init(rawValue:)) != nil {
                    backgroundChoice = saved
                } else {
                    backgroundChoice = photo == nil ? "off" : "photo"
                }
            }
            .onChange(of:selection) { _,item in
                guard let item else { return }
                Task {
                    defer { selection = nil }
                    guard let d = try? await item.loadTransferable(type:Data.self),let image = Self.thumbnail(d),
                          let writer = CGImageDestinationCreateWithURL(file as CFURL,UTType.jpeg.identifier as CFString,1,nil) else { failed = true;return }
                    CGImageDestinationAddImage(writer,image,nil)
                    if CGImageDestinationFinalize(writer) { photo = image; if !cover { choose("photo") } } else { failed = true }
                }
            }.alert("Не удалось сохранить фото",isPresented:$failed) { Button("OK") {} }
    }
}

struct Extras: View {
    @ObservedObject var m:HomeModel

    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            Label("Оформление",systemImage:"paintpalette.fill").font(.headline)
            Picker("Тема",selection:$m.look.theme) {
                ForEach(["Системная","По солнцу","Светлая","Тёмная","OLED"],id:\.self) { Text($0) }
            }
            Toggle("Liquid Glass",isOn:$m.look.glass)
            SkySettings()
            Toggle("Умное избранное",isOn:$m.smartEnabled)
            Text("После двух обращений в одно время суток устройство может появиться на главной. Учитываются последние 28 дней на этом устройстве. Отключение очищает историю подсказок.").font(.caption).foregroundStyle(.secondary)
            if !m.recentUses.isEmpty {
                Button("Очистить историю подсказок") { m.recentUses = [:] }
            }
            Text("По умолчанию фоны комнат выключены. Нажмите значок фото, чтобы выбрать интерьер или свой снимок и настроить размытие. Удерживайте название комнаты для выбора цвета. Удерживайте плитку для выбора значка и цвета. Перетащите её на другую плитку в той же комнате или в избранном.").font(.caption).foregroundStyle(.secondary)
            #if os(iOS)
            Toggle("Тактильный отклик",isOn:$m.look.haptics)
            if m.allDevices.contains(where:{$0.kind.hasPrefix("light") && $0.on != nil}) || ud.object(forKey:"exitLights") != nil {
                Divider()
                AwaySettings(model:m)
            }
            #else
            DesktopSettings(model:m)
            #endif
            Divider()
            IconChoice()
        }.toggleStyle(.switch).card()
    }
}

struct IconChoice: View {
    static let variants = ["Icon", "Violet", "Grape", "Rose", "Coral", "Ruby", "Sunset", "Amber", "Cream", "Lime", "Forest", "Mint", "Lagoon", "Sky", "Ocean", "Indigo", "Midnight", "Graphite"]
    static let labels = ["Сирень", "Ирис", "Слива", "Роза", "Коралл", "Рубин", "Апельсин", "Янтарь", "Песок", "Лайм", "Лес", "Мята", "Бирюза", "Небо", "Океан", "Индиго", "Ночь", "Графит"]
    @State private var problem = ""
    #if os(iOS)
    @State private var chosen = UIApplication.shared.alternateIconName ?? "Icon"
    #else
    @AppStorage("desktopIcon") private var chosen = "Icon"
    @AppStorage("desktopIconProblem") private var finderIssue = false
    @State private var picked = Color(red:0.71,green:0.58,blue:0.87)
    static func storedColor() -> Color {
        let rgb = ud.object(forKey:"desktopTint") as? Int ?? 0xB695DF
        return Color(red:Double((rgb>>16)&255)/255,green:Double((rgb>>8)&255)/255,blue:Double(rgb&255)/255)
    }
    func applyTint() {
        guard let c = NSColor(picked).usingColorSpace(.sRGB) else { return }
        func byte(_ f:CGFloat) -> Int { Int((min(1,max(0,f))*255).rounded()) }
        let rgb = byte(c.redComponent)*65536 + byte(c.greenComponent)*256 + byte(c.blueComponent)
        if Self.restore("Custom",rgb:rgb) {
            ud.set(rgb,forKey:"desktopTint")
            chosen = "Custom"
        }
    }
    @discardableResult
    static func restore(_ selection:String? = nil,rgb:Int? = nil) -> Bool {
        let key = selection ?? ud.string(forKey:"desktopIcon") ?? "Icon"
        let resource = key == "Custom" ? "Icon" : key
        guard variants.contains(resource), let file = Bundle.main.url(forResource:resource,withExtension:"png",subdirectory:"Media"),
              let image = NSImage(contentsOf:file) else { return false }
        let custom:NSImage?
        if key == "Custom" {
            guard let tinted = IconTint.icon(image,rgb:rgb ?? ud.integer(forKey:"desktopTint")) else { return false }
            custom = tinted
        } else { custom = key == "Icon" ? nil : image }
        if selection != nil || key != "Icon" || ud.bool(forKey:"desktopIconProblem") {
            let success = FinderIcon.apply(custom,to:Bundle.main.bundleURL)
            ud.set(!success,forKey:"desktopIconProblem")
            if !success && selection != nil { return false }
        }
        NSApp.applicationIconImage = custom
        return true
    }
    #endif
    func select(_ key:String) {
        #if os(iOS)
        guard key != chosen else { return }
        guard UIApplication.shared.supportsAlternateIcons else { problem = "Смена значка недоступна на этом устройстве"; return }
        UIApplication.shared.setAlternateIconName(key == "Icon" ? nil : key) { error in
            DispatchQueue.main.async {
                chosen = UIApplication.shared.alternateIconName ?? "Icon"
                problem = error?.localizedDescription ?? (chosen == key ? "" : "iOS не подтвердила смену значка. Проверьте подпись приложения.")
            }
        }
        #else
        if Self.restore(key) { chosen = key }
        #endif
    }
    var body: some View {
        VStack(alignment:.leading,spacing:10) {
            Text("Иконка приложения").font(.headline)
                #if os(iOS)
                .onAppear { chosen = UIApplication.shared.alternateIconName ?? "Icon" }
                .onReceive(NotificationCenter.default.publisher(for:UIApplication.didBecomeActiveNotification)) { _ in
                    chosen = UIApplication.shared.alternateIconName ?? "Icon"
                }
                #endif
            LazyVGrid(columns:[GridItem(.adaptive(minimum:70),spacing:6)],spacing:12) {
                ForEach(Self.variants.indices,id:\.self) { i in
                    let key = Self.variants[i]
                    Button { select(key) } label: {
                        VStack(spacing:6) {
                            if let url = Bundle.main.url(forResource:key,withExtension:"png",subdirectory:"Media"),
                               let icon = NSImage(contentsOfFile:url.path) {
                                #if os(macOS)
                                let art = Image(nsImage:icon)
                                #else
                                let art = Image(uiImage:icon)
                                #endif
                                art.resizable().frame(width:48,height:48).clipShape(RoundedRectangle(cornerRadius:12))
                                    .padding(3).overlay(RoundedRectangle(cornerRadius:15).stroke(chosen == key ? purple : .clear,lineWidth:2))
                            }
                            Text(Self.labels[i]).font(.caption).lineLimit(1)
                        }.frame(maxWidth:.infinity)
                    }.buttonStyle(.plain)
                }
            }
            #if os(macOS)
            HStack {
                ColorPicker("Свой цвет",selection:$picked,supportsOpacity:false)
                if chosen == "Custom" { Image(systemName:"checkmark.circle.fill").foregroundStyle(.green) }
                Button("Применить"){ applyTint() }.buttonStyle(.bordered)
            }.onAppear { picked = Self.storedColor() }
            if finderIssue {
                Text("Не удалось изменить значок в Finder. Переместите приложение в доступную для записи папку «Программы» и повторите выбор.").font(.caption).foregroundStyle(.secondary)
            }
            #else
            if !problem.isEmpty { Text(problem).foregroundStyle(.secondary).font(.caption) }
            #endif
        }
    }
}

struct ProcessPreferences:View {
    @ObservedObject var m:HomeModel
    var body:some View {
        let kettle = m.allDevices.contains(where:{$0.isKettle})
        #if os(macOS)
        let visible = kettle || m.allDevices.contains(where:{$0.isProcess})
        #else
        let visible = kettle
        #endif
        if visible {
            SectionTitle(text:"Процессы и уведомления",symbol:"bell.badge")
            VStack(spacing:0) {
                #if os(macOS)
                SetRow(symbol:"flame.fill",tint:heatOrange,title:"Показывать процесс в строке меню",sub:nil,
                       get:{ m.barBusy },set:{ m.barBusy = $0 })
                if kettle { Divider().padding(.leading,42) }
                #endif
                if kettle {
                    SetRow(symbol:"bell.fill",tint:.orange,title:"Звук, когда чайник готов",sub:nil,
                           get:{ m.doneSound },set:{ m.doneSound = $0 })
                }
            }.card()
        }
    }
}
