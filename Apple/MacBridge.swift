#if os(macOS)
import Foundation
import Security
import CryptoKit
import Network
import WidgetKit
import SwiftUI

// For the ad-hoc Mac build only. A loopback reader receives an encrypted
// snapshot for the explicitly approved widget. No commands or tokens cross it.
enum DesktopBoard {
    static let port:NWEndpoint.Port = 49783
    static let algorithm = SecKeyAlgorithm.eciesEncryptionCofactorX963SHA256AESGCM
    static let publicKeySlot = "approved.widget.v1"
    static func fingerprint(_ bytes:Data) -> String {
        SHA256.hash(data:bytes).prefix(4).map { String(format:"%02X",$0) }.joined()
    }
    static func attrs(_ kind:CFString) -> CFDictionary {
        ([kSecAttrKeyType:kSecAttrKeyTypeECSECPrimeRandom,kSecAttrKeySizeInBits:256,kSecAttrKeyClass:kind] as [CFString:Any]) as CFDictionary
    }
}
#if HOME_EXTENSION
final class LocalReader {
    private static let key:SecKey? = {
        let slot = "desktop.widget.private"
        if let bytes = UserDefaults.standard.data(forKey:slot),
           let key = SecKeyCreateWithData(bytes as CFData,DesktopBoard.attrs(kSecAttrKeyClassPrivate),nil) { return key }
        let params = ([kSecAttrKeyType:kSecAttrKeyTypeECSECPrimeRandom,kSecAttrKeySizeInBits:256] as [CFString:Any]) as CFDictionary
        guard let key = SecKeyCreateRandomKey(params,nil),let raw = SecKeyCopyExternalRepresentation(key,nil) else { return nil }
        UserDefaults.standard.set(raw as Data,forKey:slot)
        return key
    }()
    static var pairing:(URL,String)? {
        guard let key,let publicPart = SecKeyCopyPublicKey(key),let external = SecKeyCopyExternalRepresentation(publicPart,nil) else { return nil }
        let bytes = external as Data
        var parts = URLComponents(string:"madethishome://connect-widget")!
        parts.queryItems = [URLQueryItem(name:"key",value:bytes.base64EncodedString())]
        guard let url = parts.url else { return nil }
        return (url,DesktopBoard.fingerprint(bytes))
    }
    private let queue = DispatchQueue(label:"home.local.reader")
    private let socket = NWConnection(host:"127.0.0.1",port:DesktopBoard.port,using:.tcp)
    private var completion:CheckedContinuation<HomeSnapshot?,Never>?
    private var payload = Data()
    func load() async -> HomeSnapshot? {
        await withCheckedContinuation { result in
            queue.async {
                self.completion = result
                self.socket.start(queue:self.queue)
                self.receive()
                self.queue.asyncAfter(deadline:.now()+3) { self.finish(nil) }
            }
        }
    }
    private func receive() {
        socket.receive(minimumIncompleteLength:1,maximumLength:65536) { bytes,_,complete,error in
            guard self.completion != nil else { return }
            if let bytes { self.payload.append(bytes) }
            guard error == nil,self.payload.count < 2097152 else { self.finish(nil);return }
            if !complete { self.receive();return }
            guard let key = Self.key,!self.payload.isEmpty,
                  let raw = SecKeyCreateDecryptedData(key,DesktopBoard.algorithm,self.payload as CFData,nil) else { self.finish(nil);return }
            self.finish(try? JSONDecoder().decode(HomeSnapshot.self,from:raw as Data))
        }
    }
    private func finish(_ data:HomeSnapshot?) {
        guard let end = completion else { return }
        completion = nil
        socket.cancel()
        end.resume(returning:data)
    }
}
#else
import AppKit
final class LocalPublisher: ObservableObject {
    static let shared = LocalPublisher()
    private var listener:NWListener?
    private var sent = Date.distantPast
    private var cached:Data?
    @Published var note = "Добавьте виджет, выберите режим и нажмите «Связать»."
    func start() {
        guard HomeSnapshot.store == nil,listener == nil,
              let bytes = ud.data(forKey:DesktopBoard.publicKeySlot),
              let recipient = SecKeyCreateWithData(bytes as CFData,DesktopBoard.attrs(kSecAttrKeyClassPublic),nil) else { return }
        let params = NWParameters.tcp
        params.requiredInterfaceType = .loopback
        params.requiredLocalEndpoint = .hostPort(host:"127.0.0.1",port:DesktopBoard.port)
        do {
            let service = try NWListener(using:params)
            listener = service
            service.stateUpdateHandler = { [weak self] state in
                switch state {
                case .ready:
                    self?.note = "Виджет подключён · " + DesktopBoard.fingerprint(bytes)
                    WidgetCenter.shared.reloadTimelines(ofKind:"HomeTiles")
                case .failed(let error): self?.note = error.localizedDescription; self?.listener = nil
                default:break
                }
            }
            service.newConnectionHandler = { [weak self] connection in
                guard let self,ud.data(forKey:DesktopBoard.publicKeySlot) == bytes else { connection.cancel();return }
                if Date().timeIntervalSince(self.sent)>0.5 {
                    let snapshot = HomeSnapshot.read() ?? HomeSnapshot(date:Date(),tiles:[])
                    guard let plain = try? JSONEncoder().encode(snapshot),
                          let encrypted = SecKeyCreateEncryptedData(recipient,DesktopBoard.algorithm,plain as CFData,nil) else { connection.cancel();return }
                    self.cached = encrypted as Data
                    self.sent = Date()
                }
                connection.start(queue:.main)
                connection.send(content:self.cached,contentContext:.finalMessage,isComplete:true,completion:.contentProcessed { _ in connection.cancel() })
                DispatchQueue.main.asyncAfter(deadline:.now()+4) { connection.cancel() }
            }
            service.start(queue:.main)
        } catch { note = error.localizedDescription }
    }
    func disconnect() {
        listener?.cancel()
        listener = nil
        cached = nil
        sent = .distantPast
        ud.removeObject(forKey:DesktopBoard.publicKeySlot)
        note = "Виджет отключён. Для подключения нажмите «Связать» в виджете."
        WidgetCenter.shared.reloadTimelines(ofKind:"HomeTiles")
    }
    func confirm(_ url:URL) {
        guard HomeSnapshot.store == nil,let b64 = URLComponents(url:url,resolvingAgainstBaseURL:false)?.queryItems?.first(where: { $0.name == "key" })?.value,
              let data = Data(base64Encoded:b64),data.count == 65,
              SecKeyCreateWithData(data as CFData,DesktopBoard.attrs(kSecAttrKeyClassPublic),nil) != nil else { return }
        NSApp.activate(ignoringOtherApps:true)
        let alert = NSAlert()
        alert.messageText = "Связать виджет · "+DesktopBoard.fingerprint(data)
        alert.informativeText = "Разрешите доступ к названиям и показаниям только если вы нажали «Связать» на рабочем столе и видите там этот же код."
        alert.addButton(withTitle:"Отмена")
        alert.addButton(withTitle:"Код совпадает")
        guard alert.runModal() == .alertSecondButtonReturn else { return }
        disconnect()
        ud.set(data,forKey:DesktopBoard.publicKeySlot)
        start()
    }
}
struct ReceiverSettings:View {
    @ObservedObject var server = LocalPublisher.shared
    var body:some View {
        Text(server.note)
        if ud.data(forKey:DesktopBoard.publicKeySlot) != nil {
            Button("Отключить виджет",role:.destructive) { server.disconnect() }
        }
    }
}
#endif
#endif
