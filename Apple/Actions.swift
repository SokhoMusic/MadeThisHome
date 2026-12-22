import Foundation
import AppIntents

enum QuickError: LocalizedError {
    case setup, unavailable, rejected
    var errorDescription: String? {
        switch self {
        case .setup: return "Проверьте вход в Made This Home."
        case .unavailable: return "Объект недоступен. Обновите список в приложении."
        case .rejected: return "Яндекс не подтвердил выполнение команды."
        }
    }
}

struct ShortcutItem: Codable, Equatable {
    let id: String
    let title: String
    let scene: Bool
}

enum QuickAccess {
    private static let key = "shortcuts.v1"
    static var catalog: [ShortcutItem] {
        guard let data = UserDefaults.standard.data(forKey:key) else { return [] }
        return (try? JSONDecoder().decode([ShortcutItem].self,from:data)) ?? []
    }
    static func replaceCatalog(_ items: [ShortcutItem]) {
        guard items != catalog else { return }
        UserDefaults.standard.set(try? JSONEncoder().encode(items), forKey:key)
        HomeShortcuts.updateAppShortcutParameters()
    }

    static func request(_ path: String, body: [String:Any]? = nil) async throws -> [String:Any] {
        let token = Keychain.get()
        guard let token, let url = URL(string:"https://api.iot.yandex.net/v1.0/"+path) else { throw QuickError.setup }
        var req = URLRequest(url:url,cachePolicy:.reloadIgnoringLocalCacheData,timeoutInterval:12)
        req.setValue("Bearer "+token,forHTTPHeaderField:"Authorization")
        if let body {
            req.httpMethod = "POST"
            req.httpBody = try JSONSerialization.data(withJSONObject:body)
            req.setValue("application/json",forHTTPHeaderField:"Content-Type")
        }
        let (data,r) = try await URLSession.shared.data(for:req)
        guard let code = (r as? HTTPURLResponse)?.statusCode,(200...299).contains(code) else { throw QuickError.rejected }
        let j = (try? JSONSerialization.jsonObject(with:data) as? [String:Any]) ?? [:]
        if j["status"] as? String == "error" { throw QuickError.rejected }
        return j
    }

    static func run(_ id: String, power: Bool? = nil) async throws {
        guard let tile = catalog.first(where: { $0.id == id }) else { throw QuickError.unavailable }
        let raw = tile.scene ? String(id.dropFirst(6)) : id
        guard !raw.isEmpty, raw.allSatisfy({ $0.isLetter || $0.isNumber || "-_".contains($0) }) else { throw QuickError.unavailable }
        if tile.scene {
            guard power == nil else { throw QuickError.unavailable }
            _ = try await request("scenarios/"+raw+"/actions",body:[:])
        } else {
            var desired = power
            if desired == nil {
                let info = try await request("devices/"+raw)
                let caps = info["capabilities"] as? [[String:Any]]
                guard let cap = caps?.first(where: { $0["type"] as? String == "devices.capabilities.on_off" }),
                      let state = cap["state"] as? [String:Any], let on = state["value"] as? Bool else { throw QuickError.unavailable }
                desired = !on
            }
            guard let on = desired else { throw QuickError.unavailable }
            let action: [String:Any] = ["type":"devices.capabilities.on_off","state":["instance":"on","value":on] as [String:Any]]
            let device: [String:Any] = ["id":raw,"actions":[action]]
            let result = try await request("devices/actions",body:["devices":[device]])
            guard let list = result["devices"] as? [[String:Any]],let row = list.first(where: { $0["id"] as? String == raw }),
                  let caps = (row["capabilities"] ?? row["actions"]) as? [[String:Any]],
                  let state = caps.first?["state"] as? [String:Any],let status = state["action_result"] as? [String:Any],
                  status["status"] as? String == "DONE" else { throw QuickError.rejected }
        }
    }
}

struct HomeObject: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Устройство или сценарий"
    static var defaultQuery = HomeQuery()
    let id: String
    let name: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title:"\(name)") }
    init(_ tile: ShortcutItem) { id = tile.id; name = tile.title }
}
struct HomeQuery: EntityStringQuery {
    var values: [HomeObject] { QuickAccess.catalog.map(HomeObject.init) }
    func entities(for identifiers:[String]) async throws -> [HomeObject] { values.filter { identifiers.contains($0.id) } }
    func suggestedEntities() async throws -> [HomeObject] { values }
    func entities(matching string:String) async throws -> [HomeObject] { values.filter { $0.name.localizedCaseInsensitiveContains(string) } }
}
enum PowerMode: String, AppEnum {
    case toggle, turnOn, turnOff
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Действие"
    static var caseDisplayRepresentations: [PowerMode:DisplayRepresentation] = [.toggle:"Переключить или запустить",.turnOn:"Включить",.turnOff:"Выключить"]
}
struct RunHome: AppIntent {
    static var title: LocalizedStringResource = "Управлять домом"
    static var description = IntentDescription("Включить или выключить устройство. Для сценария выберите запуск.")
    static var openAppWhenRun = false
    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    @Parameter(title:"Устройство или сценарий") var target: HomeObject
    @Parameter(title:"Действие",default:.toggle) var mode: PowerMode
    init() {}
    func perform() async throws -> some IntentResult {
        try await QuickAccess.run(target.id,power:mode == .toggle ? nil : mode == .turnOn)
        return .result()
    }
}
struct HomeShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent:RunHome(),phrases:["Управлять домом в \(.applicationName)","Запусти \(\.$target) в \(.applicationName)"],shortTitle:"Управлять домом",systemImageName:"house.fill")
    }
}
