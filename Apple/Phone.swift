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

final class PhoneLogin: NSObject, ASWebAuthenticationPresentationContextProviding {
    static let shared = PhoneLogin()
    private var session: ASWebAuthenticationSession?
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first ?? UIWindow()
    }
    private var attempt:UUID?
    func cancel() {
        attempt = nil
        session?.cancel()
        session = nil
    }
    func begin(_ model: HomeModel,url:URL) {
        cancel()
        let id = UUID()
        attempt = id
        // The loopback listener delivers the token. Closing the sheet cancels only this attempt.
        let web = ASWebAuthenticationSession(url:url,callbackURLScheme:nil) { [weak model] _,_ in
            DispatchQueue.main.async {
                guard self.attempt == id else { return }
                model?.cancelLogin()
            }
        }
        web.presentationContextProvider = self
        session = web
        if !web.start() { model.cancelLogin("Не удалось открыть Яндекс ID") }
    }
}
#endif

#if os(iOS)
import CoreLocation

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
