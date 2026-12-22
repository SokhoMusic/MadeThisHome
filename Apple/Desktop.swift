#if os(macOS)
import AppKit
import UniformTypeIdentifiers
import SwiftUI
import Carbon.HIToolbox
import CoreSpotlight
import ServiceManagement

final class DesktopTools: NSObject, NSWindowDelegate, ObservableObject {
    static let shared = DesktopTools()
    weak var model: HomeModel?
    var window: NSWindow?
    @Published var pinned = ud.bool(forKey:"pinWindow") {
        didSet { ud.set(pinned,forKey:"pinWindow"); window?.level = pinned ? .floating : .normal }
    }
    @Published var hotkeys = ud.bool(forKey:"useHotkeys") {
        didSet { ud.set(hotkeys,forKey:"useHotkeys");registerKeys() }
    }
    @Published var warning = ""
    @Published var launch = SMAppService.mainApp.status == .enabled
    @Published var programs = ud.dictionary(forKey:"lampApps") as? [String:String] ?? [:] {
        didSet { ud.set(programs,forKey:"lampApps") }
    }
    @Published var searchable = ud.bool(forKey:"spotlight") {
        didSet { ud.set(searchable,forKey:"spotlight"); index(force:true) }
    }
    var refs: [EventHotKeyRef] = []
    var handle: EventHandlerRef?
    var lastIndex:[String] = []
    func setup(_ m:HomeModel) {
        model = m
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(started(_:)),name:NSWorkspace.didLaunchApplicationNotification,object:nil)
        var spec = EventTypeSpec(eventClass:OSType(kEventClassKeyboard),eventKind:UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(),{ _,event,_ in
            var key = EventHotKeyID(signature:0,id:0)
            let result = GetEventParameter(event,EventParamName(kEventParamDirectObject),EventParamType(typeEventHotKeyID),nil,MemoryLayout<EventHotKeyID>.size,nil,&key)
            guard result == noErr,key.signature == 0x4D54484D else { return OSStatus(eventNotHandledErr) }
            let slot = Int(key.id)
            DispatchQueue.main.async { DesktopTools.shared.run(slot) }
            return noErr
        },1,&spec,nil,&handle)
        registerKeys()
    }
    func registerKeys() {
        for ref in refs { UnregisterEventHotKey(ref) }
        refs.removeAll()
        warning = ""
        guard hotkeys else { return }
        let codes = [kVK_ANSI_1,kVK_ANSI_2,kVK_ANSI_3,kVK_ANSI_4,kVK_ANSI_5,kVK_ANSI_6,kVK_ANSI_7,kVK_ANSI_8,kVK_ANSI_9]
        for (i,key) in codes.enumerated() {
            var ref: EventHotKeyRef?
            let id = EventHotKeyID(signature:0x4D54484D,id:UInt32(i))
            let status = RegisterEventHotKey(UInt32(key),UInt32(cmdKey|optionKey),id,GetApplicationEventTarget(),0,&ref)
            if let ref,status == noErr { refs.append(ref) }
            else { warning = "Часть сочетаний уже занята" }
        }
    }
    func run(_ index:Int) {
        guard hotkeys,let m = model,m.token != nil,m.favDevices.indices.contains(index) else { return }
        let d = m.favDevices[index]
        guard d.online,let on = d.on,["light","socket","switch"].contains(d.cat) else { NSSound.beep();return }
        m.setOn(d.id,!on)
    }
    @objc func started(_ n:Notification) {
        guard let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
              let id = app.bundleIdentifier,let lamp = programs[id],let m = model,m.token != nil,
              let d = m.allDevices.first(where:{ $0.id == lamp && $0.online && $0.kind.hasPrefix("light") }),d.on == false else { return }
        m.setOn(lamp,true)
    }
    func chooseApp(_ id:String) {
        let picker = NSOpenPanel()
        picker.allowedContentTypes = [.applicationBundle]
        picker.directoryURL = URL(fileURLWithPath:"/Applications")
        if picker.runModal() == .OK,let url = picker.url,let key = Bundle(url:url)?.bundleIdentifier { programs[key] = id }
    }
    func open() {
        guard let m = model else { return }
        if window == nil {
            let w = NSWindow(contentRect:NSRect(x:0,y:0,width:900,height:760),styleMask:[.titled,.resizable,.closable,.miniaturizable],backing:.buffered,defer:false)
            w.title = "Made This Home"
            w.isReleasedWhenClosed = false
            w.contentViewController = NSHostingController(rootView:RootView(m:m,onQuit:{ NSApp.terminate(nil) },wide:true))
            w.minSize = NSSize(width:520,height:500)
            w.setContentSize(NSSize(width:900,height:760))
            w.center()
            w.setFrameAutosaveName("MadeThisHomeWindow")
            w.delegate = self
            window = w
        }
        window?.level = pinned ? .floating : .normal
        NSApp.activate(ignoringOtherApps:true)
        window?.makeKeyAndOrderFront(nil)
        m.opened()
    }
    func windowWillClose(_ notification:Notification) { model?.closed() }
    func index(force:Bool = false) {
        guard let m = model else { return }
        let items = searchable && m.token != nil ? m.allDevices : []
        let state = items.map { $0.id+"|"+$0.name }
        guard force || state != lastIndex else { return }
        lastIndex = state
        let docs = items.map { device -> CSSearchableItem in
            let a = CSSearchableItemAttributeSet(contentType:.item)
            a.title = device.name
            a.contentDescription = "Made This Home · " + m.roomName(device)
            a.keywords = ["дом","устройства",m.roomName(device)]
            return CSSearchableItem(uniqueIdentifier:device.id,domainIdentifier:"devices",attributeSet:a)
        }
        let index = CSSearchableIndex.default()
        index.deleteSearchableItems(withDomainIdentifiers:["devices"]) { _ in
            if !docs.isEmpty { index.indexSearchableItems(docs,completionHandler:nil) }
        }
    }
    func login(_ enabled:Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
            launch = SMAppService.mainApp.status == .enabled
            warning = SMAppService.mainApp.status == .requiresApproval ? "Подтвердите автозапуск в системных настройках" : ""
        } catch { warning = error.localizedDescription }
    }
}
extension AppDelegate {
    func application(_ application:NSApplication,continue userActivity:NSUserActivity,restorationHandler:@escaping ([any NSUserActivityRestoring])->Void) -> Bool {
        guard userActivity.activityType == CSSearchableItemActionType,let id = userActivity.userInfo?[CSSearchableItemActivityIdentifier] as? String else { return false }
        DesktopTools.shared.open()
        model.detailID = id
        return true
    }
}
struct DesktopSettings: View {
    @ObservedObject var model:HomeModel
    @ObservedObject var tools = DesktopTools.shared
    var body: some View {
        Divider()
        Label("На этом Mac",systemImage:"desktopcomputer").bold()
        Button("Открыть большое окно") { tools.open() }
        Toggle("Поверх других окон",isOn:$tools.pinned)
        Toggle("При входе в систему",isOn:Binding(get:{ tools.launch },set:{ tools.login($0) }))
        Toggle("Поиск устройств в Spotlight",isOn:$tools.searchable)
        Toggle("Горячие клавиши ⌥⌘1–9",isOn:$tools.hotkeys)
        if tools.hotkeys {
            Text("По порядку в избранном. Только свет, розетки и выключатели.").font(.caption).foregroundStyle(.secondary)
            ForEach(Array(model.favDevices.prefix(9).enumerated()),id:\.offset) { i,d in
                Text("⌥⌘\(i+1)   \(d.name)" + (["light","socket","switch"].contains(d.cat) ? "" : " · недоступно")).font(.caption)
            }
        }
        Menu("Включать свет при запуске программы…") {
            ForEach(model.allDevices.filter { $0.kind.hasPrefix("light") && $0.on != nil }) { d in
                Button(d.name) { tools.chooseApp(d.id) }
            }
        }
        ForEach(tools.programs.keys.sorted(),id:\.self) { app in
            HStack {
                Text(app+" → "+(model.device(tools.programs[app] ?? "")?.name ?? "—")).font(.caption)
                Spacer()
                Button("Убрать") { tools.programs[app] = nil }
            }
        }
        if !tools.warning.isEmpty { Text(tools.warning).font(.caption).foregroundStyle(.orange) }
    }
}
#endif
