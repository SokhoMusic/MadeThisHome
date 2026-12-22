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

    func widgetReadings() -> Readings {
        let now = Date()
        let sensors = allDevices.filter { !$0.isKettle && ["sensor","climate","other"].contains($0.cat) }
        func average(_ type:String) -> Double? {
            Comfort.mean(sensors.filter(\.online).flatMap { d in
                d.props.filter { $0.instance == type && ($0.updated == 0 || now.timeIntervalSince1970-$0.updated < 3600) }.map(\.value)
            })
        }
        var groups = Array(repeating:[Double](),count:24)
        let end = now.timeIntervalSince1970
        for sensor in sensors {
            for pair in (history[sensor.id+"|temperature"] ?? []).reversed() {
                let elapsed = end - pair[0]
                if elapsed >= 86400 { break }
                if elapsed >= 0 { groups[23-Int(elapsed/3600)].append(pair[1]) }
            }
        }
        let costs = meter.days[MeterBook.day(now)] ?? [:]
        let amounts = allDevices.compactMap { costs[$0.id]?.kWh }
        return Readings(temperature:average("temperature"),humidity:average("humidity"),co2:average("co2_level"),
                        energy:amounts.isEmpty ? nil : amounts.reduce(0,+),hourly:groups.map(Comfort.mean))
    }

    func publishSnapshot() {
        #if os(macOS)
        DesktopTools.shared.index()
        #endif
        #if os(iOS)
        let active = token == nil ? [] : busyDevices
        Task { @MainActor in LiveMonitor.refresh(active) }
        #endif
        let order = scopedRooms.flatMap { r in sortedIDs(r.devices.map(\.id),room:r.id) }
        let byID = Dictionary(allDevices.map { ($0.id,$0) },uniquingKeysWith:{ a,_ in a })
        var tiles:[HomeTile] = token == nil ? [] : order.compactMap { byID[$0] }.map { d in
            let action = d.on != nil && ["light","socket","switch"].contains(d.cat)
            let detail = tileBits(d).prefix(2).map(\.text).joined(separator:" · ")
            let text = detail.isEmpty ? (d.on == true ? "Включено" : "Выключено") : detail
            return HomeTile(id:d.id,title:d.name,symbol:look.symbols[d.id] ?? d.symbol,
                            value:d.online ? text : "Не в сети",lit:d.online && d.on == true,
                            actionable:action,online:d.online,favorite:favs.contains(d.id))
        }
        if token != nil {
            tiles += scenarios.map { s in
                HomeTile(id:"scene:"+s.id,title:s.name,symbol:"play.fill",value:"Запустить",lit:false,actionable:true,scene:true,favorite:favs.contains("scene:"+s.id))
            }
        }
        let previous = HomeSnapshot.read()
        let stats = token == nil ? Readings() : widgetReadings()
        if previous?.tiles == tiles && previous?.readings == stats && (previous?.date.timeIntervalSinceNow ?? -901) > -900 { return }
        HomeSnapshot.write(tiles,readings:stats)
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
