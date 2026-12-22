import SwiftUI
import WidgetKit
import AppIntents

enum HomeSection:String,AppEnum {
    case overview,automatic,home,scenes,stats
    static var typeDisplayRepresentation:TypeDisplayRepresentation = "Раздел дома"
    static var caseDisplayRepresentations:[HomeSection:DisplayRepresentation] = [
        .overview:"Меню",.automatic:"Избранное",.home:"Устройства",.scenes:"Сценарии",.stats:"Статистика"
    ]
    var name:String {
        switch self {
        case .overview:return "Мой дом"
        case .automatic:return "Избранное"
        case .home:return "Устройства"
        case .scenes:return "Сценарии"
        case .stats:return "Статистика"
        }
    }
    var empty:String {
        switch self {
        case .automatic:return "Отметьте звёздочкой устройство или сценарий"
        case .scenes:return "Нет сценариев"
        default:return "Нет устройств"
        }
    }
}
struct SelectTiles:WidgetConfigurationIntent {
    static var title:LocalizedStringResource = "Мой дом"
    @Parameter(title:"Режим",default:.overview) var section:HomeSection
}
struct TurnPage:AppIntent {
    static var title:LocalizedStringResource = "Листать виджет"
    static var isDiscoverable = false
    static var openAppWhenRun = false
    @Parameter(title:"Раздел") var key:String
    @Parameter(title:"Страница") var page:Int
    init() {}
    init(_ key:String,_ page:Int) { self.key = key; self.page = page }
    func perform() async throws -> some IntentResult {
        guard key.hasPrefix("page."),page>=0 else { return .result() }
        UserDefaults.standard.set(page,forKey:key)
        WidgetCenter.shared.reloadTimelines(ofKind:"HomeTiles")
        return .result()
    }
}
struct Entry: TimelineEntry {
    let date = Date()
    let snapshot:HomeSnapshot?
    let canRun:Bool
    let section:HomeSection
    let page:BoardPage
    let key:String
    var pairing:URL?
    var code:String?
}
struct Provider: AppIntentTimelineProvider {
    func placeholder(in context:Context) -> Entry {
        Entry(snapshot:nil,canRun:false,section:.overview,page:BoardPage([],capacity:1,page:0),key:"")
    }
    func snapshot(for configuration:SelectTiles,in context:Context) async -> Entry {
        let mode = configuration.section
        var data = HomeSnapshot.read()
        #if os(macOS)
        if HomeSnapshot.store == nil && mode != .overview { data = await LocalReader().load() }
        #endif
        let capacity = context.family == .systemLarge ? 9 : context.family == .systemMedium ? 3 : 1
        let key = "page.\(mode.rawValue).\(capacity)"
        let rows = data?.list(for:mode.rawValue) ?? []
        let page = BoardPage(rows,capacity:capacity,page:UserDefaults.standard.integer(forKey:key))
        var result = Entry(snapshot:data,canRun:QuickAccess.sharedToken() != nil,section:mode,page:page,key:key)
        #if os(macOS)
        if data == nil,HomeSnapshot.store == nil,let pair = LocalReader.pairing {
            result.pairing = pair.0
            result.code = pair.1
        }
        #endif
        return result
    }
    func timeline(for configuration:SelectTiles,in context:Context) async -> Timeline<Entry> {
        let e = await snapshot(for:configuration,in:context)
        return Timeline(entries:[e],policy:.after(Date().addingTimeInterval(900)))
    }
}
private let teal = Color(red:0.01,green:0.58,blue:0.53)
private let iris = Color(red:0.39,green:0.26,blue:0.94)
struct TileButton:View {
    let t:HomeTile
    let canRun:Bool
    var color:Color { t.scene ? iris : t.lit ? .orange : teal }
    var face:some View {
        VStack(alignment:.leading,spacing:3) {
            HStack(spacing:2) {
                Image(systemName:t.symbol).font(.system(size:15,weight:.semibold)).foregroundStyle(.white)
                    .frame(width:30,height:30).background(t.online ? color : .gray,in:RoundedRectangle(cornerRadius:10))
                Spacer(minLength:0)
                if t.lit { Circle().fill(color).frame(width:6,height:6) }
            }
            Spacer(minLength:0)
            Text(t.title).font(.caption.bold()).lineLimit(1)
            Text(t.value).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
        }.minimumScaleFactor(0.7).padding(8)
        .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.leading)
        .background(color.opacity(t.lit ? 0.19 : 0.095),in:RoundedRectangle(cornerRadius:15))
    }
    var body: some View {
        if t.actionable && t.online && canRun {
            Button(intent:RunHome(t)) { face }.buttonStyle(.plain)
        } else { Link(destination:t.url) { face } }
    }
}
struct PageHeader:View {
    let e:Entry
    @Environment(\.widgetFamily) var size
    var body:some View {
        let count = e.page.total
        let pos = e.page.number
        HStack(spacing:3) {
            if size != .systemSmall || count == 1 {
                Text(e.section.name).font(.subheadline.bold()).lineLimit(1).minimumScaleFactor(0.65)
                Spacer(minLength:0)
            }
            if count > 1 {
                Button(intent:TurnPage(e.key,(pos+count-1)%count)) {
                    Image(systemName:"chevron.left").frame(width:27,height:26)
                }.accessibilityLabel("Назад")
                Text("\(pos+1) / \(count)").monospacedDigit().font(.caption2.bold()).frame(minWidth:32)
                Button(intent:TurnPage(e.key,(pos+1)%count)) {
                    Image(systemName:"chevron.right").frame(width:27,height:26)
                }.accessibilityLabel("Далее")
            } else if let snapshot = e.snapshot,size != .systemSmall {
                Text(snapshot.date,style:.time).font(.caption2).foregroundStyle(.secondary)
            }
        }.buttonStyle(.plain).font(.caption.bold())
    }
}
struct Dashboard:View {
    let entry:Entry
    @Environment(\.widgetFamily) var size
    var compact:Bool { size == .systemSmall }
    func shortcut(_ route:String,_ title:String,_ symbol:String,_ tint:Color) -> some View {
        Link(destination:URL(string:"madethishome://"+route)!) {
            VStack(spacing:8) {
                Image(systemName:symbol).font(.title3).foregroundStyle(tint)
                Text(title).font(.caption2.bold()).lineLimit(1).minimumScaleFactor(0.7)
            }.frame(maxWidth:.infinity,maxHeight:.infinity)
                .background(tint.opacity(0.11),in:RoundedRectangle(cornerRadius:16))
        }
    }
    @ViewBuilder var content:some View {
        if entry.section == .overview {
            VStack(alignment:.leading,spacing:8) {
                Text("Мой дом").font(.headline)
                HStack(spacing:6) {
                    shortcut("home","Дом","house.fill",teal)
                    if !compact {
                        shortcut("scenes","Сцены","play.fill",iris)
                        shortcut("stats","Статистика","chart.xyaxis.line",.orange)
                    }
                }
            }
        } else if let url = entry.pairing,let code = entry.code {
            Link(destination:url) {
                VStack(spacing:6) {
                    Label("Связать",systemImage:"link").font(.subheadline.bold()).foregroundStyle(teal)
                    Text(code).font(.system(.headline,design:.monospaced))
                    Text("Сверьте код на Mac").font(.caption2).foregroundStyle(.secondary)
                }.frame(maxWidth:.infinity,maxHeight:.infinity)
            }
        } else if let data = entry.snapshot {
            if entry.section == .stats {
                StatsBoard(data:data)
            } else {
                VStack(spacing:5) {
                    PageHeader(e:entry)
                    if entry.page.items.isEmpty {
                        Text(entry.section.empty).font(.caption).multilineTextAlignment(.center).foregroundStyle(.secondary)
                            .frame(maxWidth:.infinity,maxHeight:.infinity)
                    } else {
                        let n = compact ? 1 : 3
                        let rows = (entry.page.items.count+n-1)/n
                        ForEach(0..<rows,id:\.self) { r in
                            HStack(spacing:6) {
                                ForEach(entry.page.items.dropFirst(r*n).prefix(n)) { tile in
                                    TileButton(t:tile,canRun:entry.canRun)
                                }
                            }.frame(maxHeight:.infinity)
                        }
                    }
                }.privacySensitive()
            }
        } else {
            VStack(spacing:6) {
                Image(systemName:"house.badge.exclamationmark").foregroundStyle(teal)
                Text(HomeSnapshot.store == nil ? "Нужна App Group для приложения и виджета" : "Откройте приложение и обновите дом")
                    .font(.caption).multilineTextAlignment(.center)
            }.widgetURL(URL(string:"madethishome://home"))
        }
    }
    var body:some View {
        Group {
            #if os(iOS)
            if size == .accessoryRectangular {
                if entry.section == .stats,let d = entry.snapshot {
                    VStack(alignment:.leading) {
                        Text("Включено · \(d.running) из \(d.devices.count)").font(.headline)
                        Text(StatsBoard.climate(d.readings)).font(.caption)
                    }.widgetURL(URL(string:"madethishome://stats")).privacySensitive()
                } else if let t = entry.page.items.first {
                    HStack(spacing:3) {
                        if t.actionable && t.online && entry.canRun {
                            Button(intent:RunHome(t)) { Image(systemName:t.symbol) }.buttonStyle(.plain)
                        }
                        VStack(alignment:.leading) { Text(t.title).bold(); Text(t.value) }.font(.caption).lineLimit(1)
                        if entry.page.total>1 {
                            Button(intent:TurnPage(entry.key,(entry.page.number+1)%entry.page.total)) { Image(systemName:"chevron.right") }.buttonStyle(.plain)
                        }
                    }.widgetURL(t.url).privacySensitive()
                } else { Label(entry.section.name,systemImage:"house.fill").widgetURL(URL(string:"madethishome://home")) }
            } else { content }
            #else
            content
            #endif
        }.containerBackground(for:.widget) {
            LinearGradient(colors:[teal.opacity(0.08),.clear,iris.opacity(0.045)],startPoint:.topLeading,endPoint:.bottomTrailing)
        }
    }
}
struct StatsBoard:View {
    let data:HomeSnapshot
    @Environment(\.widgetFamily) var size
    var compact:Bool { size == .systemSmall }
    static func climate(_ r:Readings) -> String {
        let items = [r.temperature.map { String(format:"%.1f°",$0) },r.humidity.map { String(format:"%.0f%%",$0) },r.co2.map { String(format:"%.0f ppm",$0) }].compactMap { $0 }
        return items.isEmpty ? "Нет данных датчиков" : items.joined(separator:" · ")
    }
    var ring:some View {
        ZStack {
            Circle().stroke(teal.opacity(0.14),lineWidth:6)
            Circle().trim(from:0,to:CGFloat(data.reachable)/CGFloat(max(1,data.devices.count)))
                .stroke(AngularGradient(colors:[teal,.cyan,teal],center:.center),style:StrokeStyle(lineWidth:6,lineCap:.round))
                .rotationEffect(.degrees(-90))
            VStack(spacing:0) {
                Text("\(data.reachable)/\(data.devices.count)").font(.system(size:16,weight:.bold,design:.rounded)).minimumScaleFactor(0.65)
                Text("в сети").font(.caption2)
            }.padding(5)
        }.frame(width:68,height:68)
    }
    var chart:some View {
        let samples = data.readings.hourly
        let points = samples.compactMap { $0 }
        let low = points.min() ?? 0,span = max(0.5,(points.max() ?? 0)-low)
        return VStack(alignment:.leading,spacing:5) {
            Text("Температура · 24 ч").font(.caption2).foregroundStyle(.secondary)
            GeometryReader { geo in
                HStack(alignment:.bottom,spacing:3) {
                    ForEach(samples.indices,id:\.self) { i in
                        let value = samples[i]
                        let ratio = value.map { 0.16+0.84*($0-low)/span } ?? 0.04
                        Capsule().fill(value == nil ? Color.secondary.opacity(0.18) : teal)
                            .frame(height:max(2,CGFloat(ratio)*geo.size.height))
                    }
                }.frame(height:geo.size.height,alignment:.bottom)
            }
        }
    }
    var body:some View {
        VStack(alignment:.leading,spacing:7) {
            HStack {
                Text("Статистика").font(.subheadline.bold())
                Spacer()
                if !compact { Text(data.date,style:.time).font(.caption2).foregroundStyle(.secondary) }
            }
            HStack(spacing:16) {
                if !compact { ring }
                VStack(alignment:.leading,spacing:5) {
                    Label("Включено · \(data.running)",systemImage:"bolt.fill").foregroundStyle(teal).font(.subheadline.bold())
                    if compact { Text("В сети · \(data.reachable) из \(data.devices.count)").font(.caption) }
                    Text(Self.climate(data.readings)).font(.caption.bold()).lineLimit(compact ? 2 : 1)
                    if let kWh = data.readings.energy {
                        Text(String(format:"%.2f кВт·ч сегодня",kWh)).font(.caption2).foregroundStyle(.secondary)
                    }
                }.minimumScaleFactor(0.7)
            }.frame(maxHeight:.infinity)
            if size == .systemLarge {
                if data.readings.hourly.contains(where: { $0 != nil }) { chart.frame(height:75) }
                HStack {
                    Label("\(data.tiles.filter(\.scene).count) сцен",systemImage:"play.fill")
                    Spacer()
                    Label("\(data.tiles.filter(\.favorite).count) в избранном",systemImage:"star.fill")
                }.font(.caption).foregroundStyle(iris)
            }
        }.frame(maxWidth:.infinity,alignment:.leading).privacySensitive().widgetURL(URL(string:"madethishome://stats"))
    }
}
struct HomeWidget:Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind:"HomeTiles",intent:SelectTiles.self,provider:Provider()) { Dashboard(entry:$0) }
            .configurationDisplayName("Made This Home")
            .description("Меню, устройства, избранное, сценарии или статистика дома.")
            #if os(iOS)
            .supportedFamilies([.systemSmall,.systemMedium,.systemLarge,.accessoryRectangular])
            #else
            .supportedFamilies([.systemSmall,.systemMedium,.systemLarge])
            #endif
    }
}
#if os(iOS)
import ActivityKit
struct LiveProcess: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for:ProcessAttributes.self) { c in
            VStack(alignment:.leading,spacing:6) {
                Label(c.attributes.name,systemImage:c.attributes.symbol).font(.headline)
                Text(c.isStale ? "Откройте дом для обновления" : c.state.detail)
                if let f = c.state.fraction,!c.isStale { ProgressView(value:f).tint(.orange) }
            }.padding()
        } dynamicIsland: { c in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Image(systemName:c.attributes.symbol).foregroundStyle(.orange) }
                DynamicIslandExpandedRegion(.center) { Text(c.attributes.name).lineLimit(1) }
                DynamicIslandExpandedRegion(.bottom) {
                    Text(c.isStale ? "Обновите данные в приложении" : c.state.detail)
                    if let f = c.state.fraction,!c.isStale { ProgressView(value:f).tint(.orange) }
                }
            } compactLeading: { Image(systemName:c.attributes.symbol).foregroundStyle(.orange) }
              compactTrailing: { Text(c.isStale ? "…" : c.state.fraction.map { "\(Int($0*100))%" } ?? "▶").font(.caption) }
              minimal: { Image(systemName:c.attributes.symbol) }
        }
    }
}
@available(iOS 18.0, *)
struct ControlChoice: ControlConfigurationIntent {
    static var title: LocalizedStringResource = "Кнопка дома"
    @Parameter(title:"Устройство или сценарий") var target: HomeObject?
}
@available(iOS 18.0, *)
struct ButtonProvider: AppIntentControlValueProvider {
    func previewValue(configuration:ControlChoice) -> HomeTile {
        HomeTile(id:"",title:"Мой дом",symbol:"house.fill",value:"",lit:false)
    }
    func currentValue(configuration:ControlChoice) async throws -> HomeTile {
        let rows = QuickAccess.catalog.filter { $0.actionable }
        guard let t = rows.first(where:{ $0.id == configuration.target?.id }) else { throw QuickError.unavailable }
        return t
    }
}
@available(iOS 18.0, *)
struct HouseControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind:"HomeButton",provider:ButtonProvider()) { tile in
            ControlWidgetButton(action:RunHome(tile)) { Label(tile.title,systemImage:tile.symbol) }
        }.displayName("Кнопка дома").description("Переключить устройство или запустить сценарий.")
    }
}
#endif
@main struct HomeWidgets: WidgetBundle {
    var body: some Widget {
        HomeWidget()
        #if os(iOS)
        LiveProcess()
        if #available(iOS 18.0,*) { HouseControl() }
        #endif
    }
}
