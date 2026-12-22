import SwiftUI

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
@MainActor final class Sky:ObservableObject {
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
    func select(_ place:Town?) {
        town = place
        ud.set(place.flatMap{try? JSONEncoder().encode($0)},forKey:"sky.town")
        report = nil
        issue = ""
        fetched = .distantPast
        Task { await update() }
    }
    func update() async {
        now = Date()
        guard let t = town,loading == nil,now.timeIntervalSince(fetched) > 1800 else { return }
        loading = t.id
        defer {
            loading = nil
            if town?.id != t.id { Task { await update() } }
        }
        do {
            let url = URL(string:"https://api.open-meteo.com/v1/forecast?latitude=\(t.latitude)&longitude=\(t.longitude)&current=weather_code,temperature_2m,is_day&daily=sunrise,sunset&timeformat=unixtime&timezone=auto&forecast_days=1")!
            let (data,_) = try await URLSession.shared.data(from:url)
            guard town?.id == t.id else { return }
            report = try JSONDecoder().decode(Forecast.self,from:data)
            fetched = Date()
            issue = ""
        } catch {
            if town?.id == t.id { issue = "Погода недоступна. Повторим запрос автоматически." }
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
        Toggle("Плавающее избранное",isOn:$dock)
        Toggle("Динамический фон",isOn:$enabled)
        DisclosureGroup(sky.town?.name ?? "Город для погоды и смены темы") {
            VStack(alignment:.leading,spacing:9) {
                Text("Open-Meteo получает поисковый запрос и координаты выбранного города. Без свежих данных день длится с 07 до 20 по местному времени. В OLED фон чёрный.")
                HStack {
                    TextField("Город",text:$query).textFieldStyle(.roundedBorder).onSubmit { Task { await search() } }
                    Button("Найти"){ Task { await search() } }
                }
                if !notice.isEmpty { Text(notice) }
                ForEach(towns) { t in
                    Button(t.label){ sky.select(t); towns = []; query = ""; notice = "" }
                }
                if let town = sky.town {
                    Text(town.label).bold()
                    if let f = sky.fresh,let a = f.daily.sunrise.first ?? nil,let b = f.daily.sunset.first ?? nil {
                        HStack {
                            Image(systemName:"sunrise"); Text(Date(timeIntervalSince1970:a),style:.time)
                            Image(systemName:"sunset"); Text(Date(timeIntervalSince1970:b),style:.time)
                        }
                    }
                    if !sky.issue.isEmpty { Text(sky.issue) }
                    Button("Удалить город"){ sky.select(nil) }
                }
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
