import SwiftUI
import WidgetKit
#if os(macOS)
import Sparkle
#else
import UIKit
#endif

#if os(macOS)
let deviceColumns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)
#else
let deviceColumns = [GridItem(.adaptive(minimum: 135), spacing: 10)]
#endif

extension HomeModel {
    func route(_ url: URL) {
        guard url.scheme == "madethishome", let host = url.host,
              let tab = ["home":0, "scenes":1, "stats":3, "device":0][host] else { return }
        quickID = nil
        detailID = nil
        filter = nil
        self.tab = tab
        if host == "device" {
            detailID = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "id" })?.value
        }
    }

    func publishSnapshot() {
        guard let store = HomeSnapshot.store else { return }
        let favorites = favDevices
        let tiles: [HomeTile] = token == nil ? [] : (favorites.isEmpty ? allDevices : favorites).prefix(3).map { d in
            HomeTile(id: d.id, title: d.name, symbol: d.symbol,
                     value: tileBits(d).first?.text ?? (d.on == true ? "Включено" : "Выключено"),
                     lit: d.online && d.on == true)
        }
        let previous = HomeSnapshot.read()
        if previous?.tiles == tiles && (previous?.date.timeIntervalSinceNow ?? -901) > -900 { return }
        store.set(try? JSONEncoder().encode(HomeSnapshot(date: Date(), tiles: tiles)), forKey: HomeSnapshot.key)
        WidgetCenter.shared.reloadTimelines(ofKind: "HomeTiles")
    }
}

enum Releases {
    static let repo = "SokhoMusic/MadeThisHome"
    static var api: URL? { URL(string: "https://api.github.com/repos/\(repo)/releases/latest") }
    static var page: URL? { URL(string: "https://github.com/\(repo)/releases/latest") }
    #if os(macOS)
    static var controller: SPUStandardUpdaterController?
    static var action: String { controller == nil ? "Скачать для Mac" : "Обновить" }
    static func start() {
        if let key = Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String, !key.isEmpty {
            controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
        }
    }
    static func install() {
        if let updater = controller { updater.checkForUpdates(nil) }
        else { NSWorkspace.shared.open(page!.appendingPathComponent("download/MadeThisHome-Mac.zip")) }
    }
    #else
    static let action = "Скачать IPA"
    static func install() {
        UIApplication.shared.open(page!.appendingPathComponent("download/MadeThisHome.ipa"))
    }
    #endif
}
