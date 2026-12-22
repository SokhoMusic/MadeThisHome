#if os(iOS)
import SwiftUI
import AuthenticationServices

@main
struct Phone: App {
    @StateObject private var model = HomeModel()
    @Environment(\.scenePhase) private var phase
    var body: some Scene {
        WindowGroup {
            RootView(m: model, onQuit: {})
                .onOpenURL { model.route($0) }
                .onChange(of: phase, initial: true) { _, value in
                    if value == .active { model.opened() }
                    if value == .background {
                        model.isOpen = false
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
