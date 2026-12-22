#if os(iOS)
import SwiftUI
import AuthenticationServices

@main
struct Phone: App {
    init() { _ = Departure.shared }
    @StateObject private var model = HomeModel()
    @Environment(\.scenePhase) private var phase
    var body: some Scene {
        WindowGroup {
            RootView(m: model, onQuit: {})
                .onOpenURL { model.route($0) }
                .onChange(of: phase, initial: true) { _, value in
                    if value == .active {
                        if model.token == nil,let stored = Keychain.get() { model.token = stored }
                        model.opened()
                    }
                    if value == .background {
                        model.isOpen = false
                        model.persistMeter()
                        model.timer?.invalidate()
                    }
                }
        }
    }
}

struct PhoneClientField: View {
    @AppStorage("clientID") var id = ""
    var body: some View {
        DisclosureGroup("Настроить вход через Яндекс") {
            Text("Укажите Client ID приложения с адресом возврата madethishome://oauth или войдите по токену ниже.")
            TextField("Client ID", text: $id).textInputAutocapitalization(.never)
                .autocorrectionDisabled().textFieldStyle(.roundedBorder)
        }.font(.footnote).padding(.horizontal, 28)
    }
}

final class PhoneLogin: NSObject, ASWebAuthenticationPresentationContextProviding {
    static let shared = PhoneLogin()
    private var session: ASWebAuthenticationSession?
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first ?? UIWindow()
    }
    func cancel() { session?.cancel(); session = nil }
    func begin(_ model: HomeModel) {
        guard session == nil else { return }
        guard clientID != defaultClientID else {
            model.showManual = true
            model.error = "Для входа нужен Client ID для iPhone или токен умного дома."
            return
        }
        let state = UUID().uuidString
        var auth = URLComponents(string: "https://oauth.yandex.ru/authorize")!
        auth.queryItems = [URLQueryItem(name:"response_type",value:"token"),
                           URLQueryItem(name:"client_id",value:clientID),
                           URLQueryItem(name:"redirect_uri",value:"madethishome://oauth"),
                           URLQueryItem(name:"state",value:state)]
        let web = ASWebAuthenticationSession(url: auth.url!, callbackURLScheme: "madethishome") { [weak model] url, error in
            DispatchQueue.main.async {
                self.session = nil
                guard let m = model else { return }
                m.waiting = false
                guard error == nil, let url = url, url.host == "oauth",
                      AuthServer.param(url.absoluteString,"state") == state,
                      let token = AuthServer.extractToken(url.absoluteString) else {
                    m.error = "Вход отменён или Яндекс не подтвердил доступ."
                    return
                }
                m.accept(token)
            }
        }
        web.presentationContextProvider = self
        session = web
        model.waiting = web.start()
        if !model.waiting { session = nil; model.error = "Не удалось открыть вход" }
    }
}
#endif

#if os(iOS)
import ActivityKit
import CoreLocation

@MainActor
enum LiveMonitor {
    static func refresh(_ devices:[Dev]) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let current = Activity<ProcessAttributes>.activities
        for activity in current where !devices.contains(where: { $0.id == activity.attributes.id }) {
            Task { await activity.end(nil,dismissalPolicy:.immediate) }
        }
        for d in devices {
            let percent = d.props.first { ["progress","program_progress","cleaning_progress"].contains($0.instance) }?.value
            let f = d.progress ?? percent.map { min(1,max(0,$0/100)) }
            let status = d.statusLine ?? "Работает"
            let detail = status + (f.map { " · \(Int($0*100))%" } ?? "")
            let state = ProcessAttributes.ContentState(detail:detail,fraction:f)
            let content = ActivityContent(state:state,staleDate:Date().addingTimeInterval(90))
            if let a = current.first(where:{ $0.attributes.id == d.id }) {
                if a.content.state != state || (a.content.staleDate?.timeIntervalSinceNow ?? 0)<40 {
                    Task { await a.update(content) }
                }
            } else if UIApplication.shared.applicationState == .active {
                let info = ProcessAttributes(id:d.id,name:d.name,symbol:d.symbol)
                _ = try? Activity.request(attributes:info,content:content,pushType:nil)
            }
        }
    }
}

final class Departure: NSObject, CLLocationManagerDelegate, ObservableObject {
    static let shared = Departure()
    let manager = CLLocationManager()
    @Published var note = UserDefaults.standard.string(forKey:"zoneNote") ?? "Отключено" {
        didSet { ud.set(note,forKey:"zoneNote") }
    }
    var pending = false
    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }
    func start(_ ids:[String]) {
        guard !ids.isEmpty,CLLocationManager.isMonitoringAvailable(for:CLCircularRegion.self) else {
            note = "Для настройки нужны лампы и доступ к геопозиции"; return
        }
        stop()
        ud.set(ids,forKey:"exitLights")
        pending = true
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse: manager.requestAlwaysAuthorization()
        default: locationManagerDidChangeAuthorization(manager)
        }
    }
    func locationManagerDidChangeAuthorization(_ manager:CLLocationManager) {
        if manager.authorizationStatus == .denied || manager.authorizationStatus == .restricted {
            stop(); note = "Геопозиция недоступна"; return
        }
        guard pending else { return }
        if manager.authorizationStatus == .authorizedAlways {
            note = "Определяем адрес…"
            manager.requestLocation()
        } else if manager.authorizationStatus == .authorizedWhenInUse {
            note = "Разрешите геопозицию «Всегда» и повторите настройку"
        }
    }
    func locationManager(_ manager:CLLocationManager,didUpdateLocations locations:[CLLocation]) {
        guard pending else { return }
        pending = false
        guard let point = locations.last,point.horizontalAccuracy >= 0,point.horizontalAccuracy <= 100,
              abs(point.timestamp.timeIntervalSinceNow)<60 else { note = "Недостаточная точность. Повторите настройку.";return }
        let region = CLCircularRegion(center:point.coordinate,radius:200,identifier:"homeExit")
        region.notifyOnEntry = false
        region.notifyOnExit = true
        manager.startMonitoring(for:region)
    }
    func locationManager(_ manager:CLLocationManager,didStartMonitoringFor region:CLRegion) {
        if region.identifier == "homeExit" { note = "Включено · радиус 200 м" }
    }
    func locationManager(_ manager:CLLocationManager,monitoringDidFailFor region:CLRegion?,withError error:Error) { note = error.localizedDescription }
    func locationManager(_ manager:CLLocationManager,didFailWithError error:Error) { note = error.localizedDescription }
    func stop() {
        pending = false
        for region in manager.monitoredRegions where region.identifier == "homeExit" { manager.stopMonitoring(for:region) }
        ud.removeObject(forKey:"exitLights")
        note = "Отключено"
    }
    func locationManager(_ manager:CLLocationManager,didExitRegion region:CLRegion) {
        guard region.identifier=="homeExit",manager.authorizationStatus == .authorizedAlways,
              let ids = ud.stringArray(forKey:"exitLights"),!ids.isEmpty else { return }
        let task = UIApplication.shared.beginBackgroundTask(withName:"Lights off")
        Task { @MainActor in
            defer { if task != .invalid { UIApplication.shared.endBackgroundTask(task) } }
            let count = await withTaskGroup(of:Int.self,returning:Int.self) { group in
                for id in ids {
                    group.addTask {
                        guard ud.stringArray(forKey:"exitLights")?.contains(id) == true else { return 0 }
                        do { try await QuickAccess.run(id,power:false); return 1 } catch { return 0 }
                    }
                }
                var total = 0
                for await result in group { total += result }
                return total
            }
            guard ud.stringArray(forKey:"exitLights") == ids else { return }
            self.note = "Последний выход · выключено \(count) из \(ids.count)"
        }
    }
}
struct AwaySettings: View {
    @ObservedObject var model: HomeModel
    @ObservedObject var location = Departure.shared
    @State var confirm = false
    var lamps: [Dev] { model.allDevices.filter { $0.kind.hasPrefix("light") && $0.on != nil } }
    var body: some View {
        VStack(alignment:.leading,spacing:8) {
            Text("Свет при уходе").bold()
            Text(location.note).font(.caption).foregroundStyle(.secondary)
            Button("Запомнить это место как дом") { confirm = true }
                .confirmationDialog("Выключать свет при выходе за 200 м от этого места, даже если дома кто-то есть?",isPresented:$confirm,titleVisibility:.visible) {
                    Button("Включить для \(lamps.count) ламп") { location.start(lamps.map(\.id)) }
                } message: { Text(lamps.map(\.name).joined(separator:", ")) }
            Button("Отключить и забыть адрес",role:.destructive) { location.stop() }
        }
    }
}
#endif
