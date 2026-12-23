import SwiftUI
import WebKit

// Only the exit event is exposed. The sample home has no access to HomeModel.
struct DemoHome: View {
    let exit: () -> Void
    var body: some View {
        if let path = Bundle.main.url(forResource:"Demo",withExtension:"html") {
            DemoBrowser(path:path,exit:exit)
        } else {
            Button("Вернуться ко входу",action:exit)
        }
    }
}

#if os(iOS)
private typealias DemoRepresentable = UIViewRepresentable
#else
private typealias DemoRepresentable = NSViewRepresentable
#endif

private struct DemoBrowser: DemoRepresentable {
    let path:URL
    let exit:()->Void
    final class Coordinator:NSObject,WKScriptMessageHandler {
        let close:()->Void
        init(_ close:@escaping ()->Void){ self.close=close }
        func userContentController(_ controller:WKUserContentController,didReceive message:WKScriptMessage) {
            if message.frameInfo.isMainFrame, message.body as? String == "exit" { close() }
        }
    }
    func makeCoordinator()->Coordinator { Coordinator(exit) }
    func makeBrowser(_ context:Context)->WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.userContentController.add(context.coordinator,name:"closeDemo")
        let view = WKWebView(frame:.zero,configuration:config)
        view.loadFileURL(path,allowingReadAccessTo:path)
        return view
    }
    #if os(iOS)
    func makeUIView(context:Context)->WKWebView { makeBrowser(context) }
    func updateUIView(_ view:WKWebView,context:Context) {}
    #else
    func makeNSView(context:Context)->WKWebView { makeBrowser(context) }
    func updateNSView(_ view:WKWebView,context:Context) {}
    #endif
}
