import SwiftUI
import CoreLocation

struct Town: Codable, Identifiable {
    let id:Int
    let name:String
    let admin1,country:String?
    let latitude,longitude:Double
    var label:String { [name,admin1,country].compactMap{$0}.joined(separator:", ") }
}
struct Forecast: Codable {
    struct Conditions: Codable { let weather_code:Int; let temperature_2m:Double; let is_day:Int }
    struct Sun: Codable { let sunrise,sunset:[Double?] }
    let current:Conditions
    let daily:Sun
    var symbol:String {
        switch current.weather_code {
        case 0,1: return current.is_day == 1 ? "sun.max.fill" : "moon.stars.fill"
        case 2,3: return "cloud.fill"
        case 45,48: return "cloud.fog.fill"
        case 71...77,85,86: return "cloud.snow.fill"
        case 95...99: return "cloud.bolt.rain.fill"
        default:return "cloud.rain.fill"
        }
    }
}
@MainActor final class Sky:NSObject, ObservableObject, CLLocationManagerDelegate {
    static let shared = Sky()
    @Published var town:Town? = ud.data(forKey:"sky.town").flatMap{try? JSONDecoder().decode(Town.self,from:$0)}
    @Published var report:Forecast?
    @Published var now = Date()
    @Published var issue = ""
    var fetched = Date.distantPast
    var loading:Int?
    var fresh:Forecast? { now.timeIntervalSince(fetched) < 7200 ? report : nil }
    var day:Bool {
        if let f = fresh {
            if let rise = f.daily.sunrise.first ?? nil,let set = f.daily.sunset.first ?? nil {
                return (rise..<max(rise,set)).contains(now.timeIntervalSince1970)
            }
            return f.current.is_day == 1
        }
        return (7..<20).contains(Calendar.current.component(.hour,from:now))
    }
    var dusk:Bool {
        if let f = fresh {
            return (f.daily.sunrise + f.daily.sunset).compactMap{$0}.contains { abs(now.timeIntervalSince1970 - $0) < 2700 }
        }
        return [7,19].contains(Calendar.current.component(.hour,from:now))
    }
    @Published private(set) var automatic = ud.object(forKey:"sky.auto") as? Bool ?? true
    @Published private var nearby:Town?
    @Published var locationNote = ""
    var place:Town? { automatic ? nearby ?? town : town }
    private let geocoder = CLGeocoder()
    private var lookupID = UUID()
    private var lastAttempt = Date.distantPast
    private var pending = false
    private lazy var locator:CLLocationManager = {
        let manager = CLLocationManager()
        manager.desiredAccuracy = kCLLocationAccuracyThreeKilometers
        manager.delegate = self
        return manager
    }()

    func setAutomatic(_ enabled:Bool) {
        automatic = enabled
        ud.set(enabled,forKey:"sky.auto")
        pending = false
        lastAttempt = .distantPast
        locationNote = ""
        lookupID = UUID()
        geocoder.cancelGeocode()
        nearby = nil
        resetWeather()
        requestWeather()
    }
    private func resetWeather() {
        report = nil
        issue = ""
        fetched = .distantPast
    }
    func select(_ place:Town?) {
        town = place
        ud.set(place.flatMap{try? JSONEncoder().encode($0)},forKey:"sky.town")
        if place != nil { setAutomatic(false) }
        else if nearby == nil { resetWeather() }
    }

    func requestWeather() {
        now = Date()
        if automatic && now.timeIntervalSince(lastAttempt) >= (nearby == nil ? 300 : 1800) {
            lastAttempt = now
            pending = true
            locationNote = "Определяем местоположение…"
            let status = locator.authorizationStatus
            if status == .denied || status == .restricted {
                unavailable()
            } else {
                #if os(iOS)
                if status == .notDetermined { locator.requestWhenInUseAuthorization() }
                else { locator.requestLocation() }
                #else
                locator.requestLocation()
                #endif
            }
        }
        if !pending { Task { await update() } }
    }
    func locationManagerDidChangeAuthorization(_ manager:CLLocationManager) {
        guard automatic else { return }
        let status = manager.authorizationStatus
        if status == .denied || status == .restricted {
            unavailable()
        } else if status != .notDetermined {
            if pending { manager.requestLocation() }
            else if nearby == nil { lastAttempt = .distantPast; requestWeather() }
        }
    }
    private func unavailable() {
        pending = false
        locationNote = "Геопозиция недоступна. Проверьте разрешение в настройках системы или выберите город вручную."
        if nearby != nil { nearby = nil; resetWeather() }
        Task { await update() }
    }
    func locationManager(_ manager:CLLocationManager,didFailWithError error:Error) {
        guard automatic && pending else { return }
        unavailable()
    }
    func locationManager(_ manager:CLLocationManager,didUpdateLocations locations:[CLLocation]) {
        guard automatic && pending else { return }
        guard let point = locations.last,point.horizontalAccuracy >= 0,
              abs(point.timestamp.timeIntervalSinceNow) < 900,
              CLLocationCoordinate2DIsValid(point.coordinate) else { unavailable(); return }
        pending = false
        locationNote = ""
        let lat = Int((point.coordinate.latitude*10).rounded())
        let lon = Int((point.coordinate.longitude*10).rounded())
        let key = -1 - (lat+900)*3601 - (lon+1800)
        if nearby?.id != key {
            nearby = Town(id:key,name:"Определяем город…",admin1:nil,country:nil,
                          latitude:Double(lat)/10,longitude:Double(lon)/10)
            resetWeather()
        }
        Task { await update() }
        geocoder.cancelGeocode()
        let request = UUID()
        lookupID = request
        Task {
            let places = try? await geocoder.reverseGeocodeLocation(point,preferredLocale:Locale(identifier:"ru_RU"))
            guard automatic, lookupID == request, let current = nearby, current.id == key else { return }
            let mark = places?.first
            if let city = mark?.locality ?? mark?.subAdministrativeArea ?? mark?.administrativeArea {
                nearby = Town(id:key,name:city,admin1:mark?.administrativeArea == city ? nil : mark?.administrativeArea,
                              country:mark?.country,latitude:current.latitude,longitude:current.longitude)
            } else if current.name == "Определяем город…" {
                nearby = Town(id:key,name:String(format:"%.1f°, %.1f°",current.latitude,current.longitude),
                              admin1:nil,country:nil,latitude:current.latitude,longitude:current.longitude)
                locationNote = "Не удалось определить город. Показаны примерные координаты."
            }
        }
    }
    func update() async {
        now = Date()
        guard let t = place,loading == nil,now.timeIntervalSince(fetched) > 1800 else { return }
        loading = t.id
        defer {
            loading = nil
            if place?.id != t.id { Task { await update() } }
        }
        do {
            let url = URL(string:"https://api.open-meteo.com/v1/forecast?latitude=\(t.latitude)&longitude=\(t.longitude)&current=weather_code,temperature_2m,is_day&daily=sunrise,sunset&timeformat=unixtime&timezone=auto&forecast_days=1")!
            let (data,_) = try await URLSession(configuration:.ephemeral).data(from:url)
            guard place?.id == t.id else { return }
            report = try JSONDecoder().decode(Forecast.self,from:data)
            fetched = Date()
            issue = ""
        } catch {
            if place?.id == t.id { issue = "Погода недоступна. Повторим запрос автоматически." }
        }
    }
}

struct SkySettings:View {
    @ObservedObject var sky = Sky.shared
    @AppStorage("sky.enabled") var enabled = true
    @AppStorage("dock.enabled") var dock = true
    @State var query = ""
    @State var towns:[Town] = []
    @State var notice = ""
    struct Results:Decodable { let results:[Town]? }
    func search() async {
        let term = query.trimmingCharacters(in:.whitespacesAndNewlines)
        guard term.count >= 2 else { notice = "Введите название города"; return }
        var url = URLComponents(string:"https://geocoding-api.open-meteo.com/v1/search")!
        url.queryItems = [.init(name:"name",value:term),.init(name:"language",value:"ru"),.init(name:"count",value:"6")]
        notice = "Поиск…"
        towns = []
        do {
            let (data,_) = try await URLSession.shared.data(from:url.url!)
            guard query.trimmingCharacters(in:.whitespacesAndNewlines) == term else { return }
            towns = try JSONDecoder().decode(Results.self,from:data).results ?? []
            notice = towns.isEmpty ? "Город не найден" : ""
        } catch { notice = "Поиск недоступен. Проверьте соединение." }
    }
    var body:some View {
        #if os(macOS)
        Toggle("Избранное в боковой панели и меню",isOn:$dock)
        #else
        Toggle("Плавающее избранное",isOn:$dock)
        #endif
        Toggle("Динамический фон",isOn:$enabled)
        Toggle("Погода по геопозиции",isOn:Binding(get:{ sky.automatic },set:{ sky.setAutomatic($0) }))
        if !sky.locationNote.isEmpty { Text(sky.locationNote).font(.caption).foregroundStyle(.secondary) }
        if !sky.issue.isEmpty { Text(sky.issue).font(.caption) }
        DisclosureGroup(sky.place?.name ?? "Выбрать город вручную") {
            VStack(alignment:.leading,spacing:9) {
                Text("Город определяет служба геокодирования Apple. При автоопределении Open-Meteo получает координаты с округлением до 0,1°. Ручной поиск отправляет название города. Выбор города отключит автоопределение. В OLED фон чёрный.")
                HStack {
                    TextField("Город",text:$query).textFieldStyle(.roundedBorder).onSubmit { Task { await search() } }
                    Button("Найти"){ Task { await search() } }
                }
                if !notice.isEmpty { Text(notice) }
                ForEach(towns) { t in
                    Button(t.label){ sky.select(t); towns = []; query = ""; notice = "" }
                }
                if let town = sky.place {
                    Text(town.label).bold()
                    if let f = sky.fresh,let a = f.daily.sunrise.first ?? nil,let b = f.daily.sunset.first ?? nil {
                        HStack {
                            Image(systemName:"sunrise"); Text(Date(timeIntervalSince1970:a),style:.time)
                            Image(systemName:"sunset"); Text(Date(timeIntervalSince1970:b),style:.time)
                        }
                    }
                }
                if let saved = sky.town { Button("Удалить город · " + saved.name){ sky.select(nil) } }
                Link("Погода и поиск городов · Open-Meteo",destination:URL(string:"https://open-meteo.com/")!)
            }.font(.caption).padding(.vertical,6)
        }
    }
}

struct SkyBackdrop:View {
    @ObservedObject var sky = Sky.shared
    @AppStorage("sky.enabled") var enabled = true
    let oled:Bool
    var body:some View {
        ZStack {
            if oled { Color.black }
            else {
                pageBG
                if enabled {
                    let code = sky.fresh?.current.weather_code ?? 0
                    let hue:Color = code >= 95 ? .purple : code >= 45 ? .indigo : code >= 2 ? .gray : sky.day ? .cyan : .indigo
                    LinearGradient(colors:[hue.opacity(0.39),hue.opacity(0.09),.clear],startPoint:.topLeading,endPoint:.bottomTrailing)
                    RadialGradient(colors:[(sky.dusk ? Color.orange : hue).opacity(0.35),.clear],center:.topTrailing,startRadius:10,endRadius:340)
                    Image(systemName:sky.fresh?.symbol ?? (sky.day ? "sun.max.fill" : "moon.stars.fill"))
                        .font(.system(size:170)).opacity(0.065).frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topTrailing).offset(x:35,y:24)
                }
            }
        }.clipped().ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
    }
}
