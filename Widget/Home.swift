import SwiftUI
import WidgetKit
import AppIntents

enum HomeSection: String,AppEnum {
    case automatic, home, scenes, stats
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Раздел дома"
    static var caseDisplayRepresentations: [HomeSection:DisplayRepresentation] = [.automatic:"Избранное",.home:"Устройства",.scenes:"Сценарии",.stats:"Статистика"]
    var name:String {
        switch self {
        case .scenes:return "Сценарии"
        case .stats:return "Статистика"
        default:return "Устройства"
        }
    }
    var symbol:String {
        switch self {
        case .scenes:return "play.fill"
        case .stats:return "chart.xyaxis.line"
        default:return "house.fill"
        }
    }
}
struct SelectTiles: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Плитки дома"
    @Parameter(title:"Режим",default:.automatic) var section:HomeSection
    @Parameter(title:"Первая плитка") var first: HomeObject?
    @Parameter(title:"Вторая плитка") var second: HomeObject?
    @Parameter(title:"Третья плитка") var third: HomeObject?
}
struct Entry: TimelineEntry {
    let date = Date()
    let snapshot: HomeSnapshot?
    let canRun: Bool
    var section:HomeSection = .automatic
}
struct Provider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> Entry { Entry(snapshot:nil,canRun:false) }
    func snapshot(for configuration:SelectTiles,in context:Context) async -> Entry {
        let data = HomeSnapshot.read()
        let ids = [configuration.first,configuration.second,configuration.third].compactMap { $0?.id }
        let items = data?.tiles ?? []
        let selection = ids.isEmpty ? Array(items.prefix(3)) : ids.compactMap { id in items.first { $0.id == id } }
        return Entry(snapshot:HomeSnapshot(date:data?.date ?? Date(),tiles:selection),canRun:QuickAccess.sharedToken() != nil,section:configuration.section)
    }
    func timeline(for configuration:SelectTiles,in context:Context) async -> Timeline<Entry> {
        let e = await snapshot(for:configuration,in:context)
        return Timeline(entries:[e],policy:.after(Date().addingTimeInterval(900)))
    }
}
struct Dashboard: View {
    let entry: Entry
    @Environment(\.widgetFamily) var size
    let violet = Color(red:0.49,green:0.36,blue:0.98)
    var tiles: [HomeTile] { entry.snapshot?.tiles ?? [] }
    func face(_ t:HomeTile) -> some View {
        VStack(alignment:.leading,spacing:4) {
            Image(systemName:t.symbol).font(.headline).foregroundStyle(.white).frame(width:31,height:31)
                .background(t.lit ? Color.orange : violet,in:RoundedRectangle(cornerRadius:10))
            Spacer(minLength:2)
            Text(t.title).font(.caption.bold())
            Text(t.value).font(.caption2).foregroundStyle(.secondary)
        }.lineLimit(1).minimumScaleFactor(0.7).padding(8)
        .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.leading)
        .background(t.lit ? Color.orange.opacity(0.22) : Color.gray.opacity(0.11),in:RoundedRectangle(cornerRadius:16))
    }
    @ViewBuilder func action<C:View>(_ t:HomeTile,@ViewBuilder content:()->C) -> some View {
        if t.actionable && entry.canRun {
            Button(intent:RunHome(t)) { content() }.buttonStyle(.plain)
        } else { Link(destination:t.url) { content() } }
    }
    @ViewBuilder var dashboard: some View {
        VStack(alignment:.leading,spacing:6) {
            HStack {
                Text("Мой дом").font(.subheadline.bold())
                Spacer()
                if !tiles.isEmpty,let date = entry.snapshot?.date {
                    Text(date,style:.time).font(.caption2).foregroundStyle(.secondary)
                }
            }
            if entry.section != .automatic {
                Link(destination:URL(string:"madethishome://"+entry.section.rawValue)!) {
                    Label(entry.section.name,systemImage:entry.section.symbol).foregroundStyle(violet).frame(maxWidth:.infinity,maxHeight:.infinity)
                }
            } else if tiles.isEmpty {
                HStack {
                    Link(destination:URL(string:"madethishome://home")!) { Label("Дом",systemImage:"house.fill") }
                    if size == .systemMedium {
                        Spacer()
                        Link(destination:URL(string:"madethishome://scenes")!) { Label("Сцены",systemImage:"play.fill") }
                        Spacer()
                        Link(destination:URL(string:"madethishome://stats")!) { Image(systemName:"chart.xyaxis.line") }
                    }
                }.frame(maxHeight:.infinity).foregroundStyle(violet)
            } else {
                HStack(spacing:6) {
                    ForEach(Array(tiles.prefix(size == .systemSmall ? 1 : 3).enumerated()),id:\.offset) { _, t in
                        action(t) { face(t) }.privacySensitive()
                    }
                }
            }
        }
    }
    var body: some View {
        Group {
            #if os(iOS)
            if size == .accessoryRectangular {
                if entry.section != .automatic {
                    Label(entry.section.name,systemImage:entry.section.symbol).widgetURL(URL(string:"madethishome://"+entry.section.rawValue))
                } else if let t = tiles.first {
                    action(t) {
                        VStack(alignment:.leading) {
                            Label(t.title,systemImage:t.symbol).font(.headline)
                            Text(t.value).font(.caption)
                        }.lineLimit(1).privacySensitive()
                    }
                } else { Label("Мой дом",systemImage:"house.fill") }
            } else { dashboard }
            #else
            dashboard
            #endif
        }.containerBackground(for:.widget) { Color.clear }
    }
}
struct HomeWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind:"HomeTiles",intent:SelectTiles.self,provider:Provider()) { Dashboard(entry:$0) }
            .configurationDisplayName("Made This Home")
            .description("Выберите устройства, датчики и сценарии.")
            #if os(iOS)
            .supportedFamilies([.systemSmall,.systemMedium,.accessoryRectangular])
            #else
            .supportedFamilies([.systemSmall,.systemMedium])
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
