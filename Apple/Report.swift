import SwiftUI

extension HomeModel {
    var meterURL:URL { historyURL.deletingLastPathComponent().appendingPathComponent("meter-v1.json") }
    func loadMeter() {
        if let data = try? Data(contentsOf:meterURL), let book = try? JSONDecoder().decode(MeterBook.self,from:data) { meter = book }
    }
    func sample(_ devices:[Dev]) {
        let now = Date()
        var book = meter
        var changed = false
        for d in devices where d.online {
            let watts = d.props.first { $0.instance == "power" }?.value
            if book.observe(id:d.id,on:d.on,watts:watts,at:now) { changed = true }
        }
        guard changed else { return }
        let write = now.timeIntervalSince(lastMeterSave) >= 60 || book.events.first?.id != meter.events.first?.id
        meter = book
        if write { persistMeter() }
    }
    func persistMeter() {
        let value = meter,url = meterURL
        lastMeterSave = Date()
        HomeModel.historyQueue.async {
            if let data = try? JSONEncoder().encode(value) { try? data.write(to:url,options:.atomic) }
        }
    }
}

struct HomeReport: View {
    @ObservedObject var model:HomeModel
    @State var month = 0
    @State var comparison = 1
    @State var week = 0
    @State var displayed = 15
    @State var selected = ""
    var calendar:Calendar { Calendar.current }
    var ids:Set<String> { Set(model.allDevices.map(\.id)) }
    var rows:[PowerEvent] { model.meter.events.filter { ids.contains($0.device) && (selected.isEmpty || $0.device == selected) } }
    func period(_ offset:Int) -> DateInterval {
        let now = Date()
        let date = calendar.date(byAdding:.month,value:-offset,to:now) ?? now
        return calendar.dateInterval(of:.month,for:date) ?? DateInterval(start:now,duration:1)
    }
    func energy(_ range:DateInterval) -> [String:Consumption] {
        model.meter.totals(from:range.start,to:range.end,ids:ids)
    }
    func usage(_ kWh:Double) -> String {
        let price = model.look.tariff
        let amount = String(format:"%.3f кВт·ч",kWh)
        return price > 0 ? amount + String(format:" · %.2f ₽",price*kWh) : amount
    }
    func total(_ range: DateInterval) -> String {
        let items = energy(range)
        return items.isEmpty ? "Нет замеров" : usage(items.values.reduce(0) { $0+$1.kWh })
    }
    func index(_ v:Int?) -> String { v.map { String($0)+" / 100" } ?? "Нет данных" }
    var conditions:[String:[Double]] {
        var dict = [String:[Double]]()
        for d in model.allDevices where d.online && d.roomSensor {
            for p in d.props where p.updated == 0 || Date().timeIntervalSince1970-p.updated < 3600 { dict[p.instance,default:[]].append(p.value) }
        }
        return dict
    }
    var scores:some View {
        let result = Comfort.scores(conditions)
        return HStack {
            if result.0 != nil { badge("Воздух · CO₂",result.0,"wind") }
            if result.1 != nil { badge("Комфорт",result.1,"house.fill") }
        }
    }
    func badge(_ title:String,_ score:Int?,_ symbol:String) -> some View {
        VStack(alignment:.leading,spacing:6) {
            Label(title,systemImage:symbol).font(.caption).foregroundStyle(.secondary)
            Text(index(score)).font(.headline).monospacedDigit()
            ProgressView(value:Double(score ?? 0),total:100).tint((score ?? 100) < 60 ? .orange : .teal)
        }.frame(maxWidth:.infinity,alignment:.leading).card()
    }
    func monthPicker(_ name:String,_ choice:Binding<Int>) -> some View {
        Picker(name,selection:choice) {
            ForEach(0..<24,id:\.self) { i in Text(dfmt("LLLL yyyy").string(from:period(i).start)).tag(i) }
        }.pickerStyle(.menu)
    }
    var bill:some View {
        let top = energy(period(month)).sorted { $0.value.kWh > $1.value.kWh }
        return VStack(alignment:.leading,spacing:10) {
            HStack {
                Text("Тариф, ₽/кВт·ч")
                TextField("Тариф",value:$model.look.tariff,format:.number.precision(.fractionLength(0...4))).textFieldStyle(.roundedBorder).frame(width:105)
                    .onChange(of:model.look.tariff) { _,v in if v < 0 { model.look.tariff = 0 } }
            }
            monthPicker("Месяц",$month)
            Text(total(period(month))).font(.headline)
            monthPicker("Сравнить с",$comparison)
            Text(total(period(comparison))).foregroundStyle(.secondary)
            Divider()
            Text("По расходу за выбранный месяц").bold()
            if top.isEmpty { Text("Ждём два замера мощности с одного устройства.").foregroundStyle(.secondary) }
            ForEach(top,id:\.key) { item in
                VStack(alignment:.leading,spacing:3) {
                    Text(model.device(item.key)?.name ?? "Устройство").bold()
                    Text(usage(item.value.kWh))
                    ProgressView(value:item.value.kWh,total:max(0.001,top.first?.value.kWh ?? 1)).tint(.orange)
                    Text(String(format:"Наблюдение %.1f ч",item.value.seconds/3600)).font(.caption2).foregroundStyle(.secondary)
                }
            }
            Text("Оценка по мощности в ваттах. Пропуски дольше 150 секунд исключены. Для обоих месяцев применяется текущий тариф. Ноль отключает расчёт стоимости.").font(.caption).foregroundStyle(.secondary)
        }.padding(.top,8)
    }
    var weekReport:some View {
        let today = calendar.startOfDay(for:Date())
        let end = calendar.date(byAdding:.day,value:1-7*week,to:today) ?? today
        let start = calendar.date(byAdding:.day,value:-7,to:end) ?? today
        let span = DateInterval(start:start,end:end)
        let switches = model.meter.events.filter { ids.contains($0.device) && $0.time >= start && $0.time < end }
        let title = dfmt("dd MMM").string(from:start)+" – "+dfmt("dd MMM").string(from:end.addingTimeInterval(-1))
        return VStack(alignment:.leading,spacing:9) {
            Stepper(title,value:$week,in:0...51)
            if hasPower { Text(total(span)).bold() }
            if hasSwitch { Text("Включений: \(switches.filter(\.on).count) · выключений: \(switches.filter { !$0.on }.count)") }
            ForEach(["temperature","humidity","co2_level"],id:\.self) { key in
                if let value = average(key,span) { Text(propTitle(key)+" · "+fmtMetric(key,value)) }
            }
            Text("Итоги за семь дней по доступным наблюдениям. Нажмите + для предыдущей недели.").font(.caption).foregroundStyle(.secondary)
        }.padding(.top,8)
    }
    func average(_ key:String,_ span:DateInterval) -> Double? {
        var values = [Double]()
        for d in model.allDevices where d.roomSensor {
            let points = model.history[d.id+"|"+key] ?? []
            for p in points where p[0] >= span.start.timeIntervalSince1970 && p[0] < span.end.timeIntervalSince1970 { values.append(p[1]) }
        }
        return Comfort.mean(values)
    }
    var events:some View {
        VStack(alignment:.leading,spacing:8) {
            Picker("Устройство",selection:$selected) {
                Text("Все").tag("")
                ForEach(model.allDevices.filter{$0.on != nil}) { d in Text(d.name).tag(d.id) }
            }
            if rows.isEmpty { Text("Переключений пока нет") }
            ForEach(rows.prefix(displayed)) { event in
                HStack {
                    Image(systemName:"power").foregroundStyle(event.on ? Color.green : Color.secondary)
                    Text(model.device(event.device)?.name ?? "—")
                    Spacer()
                    Text(event.on ? "Вкл" : "Выкл")
                    Text(dfmt("dd.MM HH:mm").string(from:event.time)).foregroundStyle(.secondary)
                }.font(.caption)
            }
            if displayed < rows.count { Button("Ещё") { displayed += 30 } }
            Text("Время обнаружения изменения. Приложение хранит до 5 000 последних событий.").font(.caption).foregroundStyle(.secondary)
        }.padding(.top,8)
    }
    var hasPower:Bool { model.allDevices.contains { d in d.props.contains { $0.instance == "power" } } }
    var hasSwitch:Bool { model.allDevices.contains { $0.on != nil } }
    var body: some View {
        let climate = Comfort.scores(conditions).1 != nil
        if hasPower || hasSwitch || climate {
            VStack(alignment:.leading,spacing:10) {
                if climate { scores }
                VStack(alignment:.leading,spacing:12) {
                    DisclosureGroup("Отчёт за неделю") { weekReport }
                    if hasPower {
                        Divider()
                        DisclosureGroup("Электричество и тариф") { bill }
                    }
                    if hasSwitch {
                        Divider()
                        DisclosureGroup("История переключений") { events }
                    }
                    if climate {
                        Divider()
                        DisclosureGroup("Как считаются оценки") {
                            Text("Комфорт — среднее доступных оценок температуры, влажности и CO₂. Оптимумы 20–24 °C и 40–60 %.").font(.caption)
                            if conditions["co2_level"] != nil {
                                Text("Воздух оценивается от 100 при 600 ppm до 0 при 2000 ppm.").font(.caption)
                            }
                        }
                    }
                }.font(.subheadline).card()
            }
        }
    }
}
