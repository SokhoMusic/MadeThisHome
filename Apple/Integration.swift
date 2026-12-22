import AppIntents
import SwiftUI
import WidgetKit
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

    func publishSnapshot() {
        #if os(macOS)
        DesktopTools.shared.index()
        #endif
        #if os(iOS)
        let active = token == nil ? [] : busyDevices
        Task { @MainActor in LiveMonitor.refresh(active) }
        #endif
        let favorites = favDevices
        let ordered = favorites + allDevices.filter { !favs.contains($0.id) }
        var tiles: [HomeTile] = token == nil ? [] : ordered.map { d in
            let action = d.on != nil && ["light","socket","switch"].contains(d.cat)
            let detail = tileBits(d).prefix(2).map(\.text).joined(separator:" · ")
            return HomeTile(id:d.id,title:d.name,symbol:look.symbols[d.id] ?? d.symbol,
                            value:detail.isEmpty ? (d.on == true ? "Включено" : "Выключено") : detail,
                            lit:d.online && d.on == true,actionable:action)
        }
        if token != nil {
            tiles += scenarios.map { HomeTile(id:"scene:"+$0.id,title:$0.name,symbol:"play.fill",value:"Запустить",lit:false,actionable:true,scene:true) }
        }
        let previous = HomeSnapshot.read()
        if previous?.tiles == tiles && (previous?.date.timeIntervalSinceNow ?? -901) > -900 { return }
        HomeSnapshot.write(tiles)
        if previous?.tiles.map(\.id) != tiles.map(\.id) { HomeShortcuts.updateAppShortcutParameters() }
        #if os(iOS)
        if #available(iOS 18.0,*) { ControlCenter.shared.reloadAllControls() }
        #endif
        WidgetCenter.shared.reloadTimelines(ofKind: "HomeTiles")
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
