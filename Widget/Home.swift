import SwiftUI
import WidgetKit

struct Entry: TimelineEntry {
    let date = Date()
    let snapshot: HomeSnapshot?
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { Entry(snapshot: nil) }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(Entry(snapshot: HomeSnapshot.read()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        completion(Timeline(entries: [Entry(snapshot: HomeSnapshot.read())], policy: .after(Date().addingTimeInterval(1800))))
    }
}

struct Dashboard: View {
    let entry: Entry
    @Environment(\.widgetFamily) var size
    let violet = Color(red: 0.49, green: 0.36, blue: 0.98)
    var tiles: [HomeTile] { entry.snapshot?.tiles ?? [] }
    func card(_ title: String, _ symbol: String, _ detail: String, _ active: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: symbol).font(.headline).foregroundStyle(.white)
                .frame(width: 32, height: 32).background(active ? Color.orange : violet, in: RoundedRectangle(cornerRadius: 11))
            Spacer(minLength: 2)
            Text(title).font(.caption.bold())
            Text(detail).font(.caption2).foregroundStyle(.secondary)
        }.lineLimit(1).minimumScaleFactor(0.75).padding(9)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(active ? Color.orange.opacity(0.22) : Color.gray.opacity(0.11), in: RoundedRectangle(cornerRadius: 16))
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Мой дом").font(.subheadline.bold())
                Spacer()
                if !tiles.isEmpty, let date = entry.snapshot?.date {
                    Text(date, style: .relative).font(.caption2).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.6)
                }
            }
            if size == .systemSmall {
                if let first = tiles.first {
                    card(first.title, first.symbol, first.value, first.lit).privacySensitive().widgetURL(first.url)
                } else {
                    card("Устройства", "house.fill", "Открыть дом", false).widgetURL(URL(string:"madethishome://home"))
                }
            } else {
                HStack(spacing: 7) {
                    if tiles.isEmpty {
                        Link(destination: URL(string:"madethishome://home")!) { card("Устройства","house.fill","Мой дом",false) }
                        Link(destination: URL(string:"madethishome://scenes")!) { card("Сценарии","play.fill","Все сцены",true) }
                        Link(destination: URL(string:"madethishome://stats")!) { card("Статистика","chart.xyaxis.line","Датчики",false) }
                    } else {
                        ForEach(tiles) { tile in
                            Link(destination: tile.url) { card(tile.title,tile.symbol,tile.value,tile.lit).privacySensitive() }
                        }
                    }
                }
            }
        }.containerBackground(for: .widget) { Color.clear }
    }
}

@main
struct HomeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "HomeTiles", provider: Provider()) { Dashboard(entry: $0) }
            .configurationDisplayName("Made This Home")
            .description("Избранные устройства или быстрый переход к разделам дома.")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}
