import AppIntents
import SwiftUI
#if os(macOS)
import Sparkle
#else
import UIKit
#endif

#if os(macOS)
let deviceColumns = [GridItem(.adaptive(minimum: 140), spacing: 10)]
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

    func refreshShortcuts() {
        #if os(macOS)
        DesktopTools.shared.index()
        #endif
        guard token != nil else { QuickAccess.replaceCatalog([]); return }
        var items = allDevices.filter {
            $0.on != nil && ["light","socket","switch"].contains($0.cat)
        }.map { ShortcutItem(id:$0.id,title:$0.name,scene:false) }
        items += scenarios.map { ShortcutItem(id:"scene:"+$0.id,title:$0.name,scene:true) }
        QuickAccess.replaceCatalog(items)
    }
}

enum Releases {
    static let repo = "SokhoMusic/MadeThisHome"
    static var api: URL? { URL(string: "https://api.github.com/repos/\(repo)/releases/latest") }
    static var page: URL? { URL(string: "https://github.com/\(repo)/releases/latest") }
    #if os(macOS)
    static let action = "Обновить"
    static func install() { InstallHomeUpdate() }
    #else
    static let action = "Скачать IPA"
    static func install() {
        UIApplication.shared.open(page!.appendingPathComponent("download/MadeThisHome.ipa"))
    }
    #endif
}
