import SwiftUI
import WebKit

/// Only a main-frame page from the approved HTTPS origin may propose a message.
/// No credentials or profile information are injected into the web view.
@available(iOS 16.0,*)
private struct MiniPage:UIViewRepresentable {
    let url:URL
    @Binding var suggestion:String
    @Binding var error:String
    @Binding var loading:Bool

    class Coordinator:NSObject,WKNavigationDelegate,WKScriptMessageHandler {
        let page:MiniPage
        init(_ page:MiniPage){self.page=page}

        func allowed(_ url:URL?)->Bool {
            guard let url,let host=url.host,host.lowercased()==page.url.host?.lowercased() else{return false}
            return url.scheme=="https" && (url.port ?? 443)==443 && url.user==nil && url.password==nil
        }
        func webView(_ view:WKWebView,decidePolicyFor action:WKNavigationAction,decisionHandler:@escaping(WKNavigationActionPolicy)->Void) {
            guard action.targetFrame != nil, allowed(action.request.url) else {
                decisionHandler(.cancel)
                if action.targetFrame?.isMainFrame != false {page.error="Можно открывать страницы только на согласованном сайте."}
                return
            }
            decisionHandler(.allow)
        }
        func webView(_ view:WKWebView,didFinish navigation:WKNavigation!) {page.loading=false}
        func webView(_ view:WKWebView,didFailProvisionalNavigation navigation:WKNavigation!,withError issue:Error) {
            if (issue as NSError).code != NSURLErrorCancelled {page.error="Страница не загрузилась."}
        }
        func webView(_ view:WKWebView,didFail navigation:WKNavigation!,withError issue:Error) {
            page.error="Не удалось открыть приложение."
        }
        func webViewWebContentProcessDidTerminate(_ view:WKWebView) {page.error="Страница закрылась."}
        func userContentController(_ controller:WKUserContentController,didReceive message:WKScriptMessage) {
            let frame=message.frameInfo
            guard message.name=="suggest",frame.isMainFrame,allowed(frame.request.url),allowed(message.webView?.url),
                  frame.securityOrigin.protocol=="https",frame.securityOrigin.host.lowercased()==page.url.host?.lowercased(),
                  page.suggestion.isEmpty,let raw=message.body as? String else{return}
            let text=raw.trimmingCharacters(in:.whitespacesAndNewlines)
            guard !text.isEmpty,text.utf8.count<=1024 else{return}
            page.suggestion=text
        }
    }

    func makeCoordinator()->Coordinator {Coordinator(self)}
    func makeUIView(context:Context)->WKWebView {
        let config=WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.userContentController.add(context.coordinator,name:"suggest")
        let bridge="""
        window.DwelGram=Object.freeze({WebApp:Object.freeze({
          sendData(text) {
            if(typeof text !== 'string' || !text.trim() || new TextEncoder().encode(text).length>1024) return false;
            window.webkit.messageHandlers.suggest.postMessage(text);
            return true;
          }
        })});
        """
        config.userContentController.addUserScript(WKUserScript(source:bridge,injectionTime:.atDocumentStart,forMainFrameOnly:true))
        let view=WKWebView(frame:.zero,configuration:config)
        view.navigationDelegate=context.coordinator
        #if targetEnvironment(simulator)
        if let file=Bundle.main.url(forResource:"MiniTest",withExtension:"html"),
           let html=try? String(contentsOf:file,encoding:.utf8) {
            let check=ProcessInfo.processInfo.arguments.contains("-DwelSampleconfirm") ? "<script>document.getElementById('next').click();document.getElementById('share').click()</script>" : ""
            view.loadHTMLString(html+check,baseURL:url)
            return view
        }
        #endif
        view.load(URLRequest(url:url))
        return view
    }
    func updateUIView(_ view:WKWebView,context:Context){}
    static func dismantleUIView(_ view:WKWebView,coordinator:Coordinator) {
        view.navigationDelegate=nil
        view.configuration.userContentController.removeScriptMessageHandler(forName:"suggest")
        view.stopLoading()
    }
}

@available(iOS 16.0,*)
struct MiniBrowser:View {
    let url:URL
    let bot:String
    let api:DwelAPI
    let reload:() async->Void
    @Environment(\.dismiss) private var dismiss
    @State private var suggestion=""
    @State private var loading=true
    @State private var busy=false
    @State private var issue=""
    @State private var error=""
    @State private var revision=0
    var body:some View {
        NavigationStack {
            ZStack {
                if error.isEmpty {
                    MiniPage(url:url,suggestion:$suggestion,error:$error,loading:$loading).id(revision)
                    if loading {ProgressView().padding().background(.regularMaterial,in:Circle())}
                } else {
                    VStack {Text(error);Button("Обновить"){loading=true;revision+=1;error=""}}
                }
            }
            .navigationTitle(url.host ?? bot).navigationBarTitleDisplayMode(.inline)
            .toolbar {ToolbarItem(placement:.cancellationAction){Button("Закрыть"){dismiss()}}}
        }
        .sheet(isPresented:Binding(get:{!suggestion.isEmpty},set:{if !$0 {suggestion="";issue=""}})){
            VStack(spacing:16) {
                Text("Отправить в чат "+bot+"?").font(.headline)
                ScrollView {Text(verbatim:suggestion).frame(maxWidth:.infinity,alignment:.leading).padding()}
                    .background(Color(uiColor:.secondarySystemBackground),in:RoundedRectangle(cornerRadius:16))
                if !issue.isEmpty {Text(issue).foregroundColor(.red)}
                Button("Отправить") {
                    guard !busy else{return}
                    busy=true
                    Task { @MainActor in
                        defer {busy=false}
                        do {
                            _ = try await api("messages",["number":bot,"body":"Мини-приложение · "+suggestion])
                            await reload()
                            suggestion=""
                            dismiss()
                        } catch {issue=error.localizedDescription}
                    }
                }.buttonStyle(.borderedProminent)
                Button("Отмена",role:.cancel){suggestion="";issue=""}
            }.padding(24).presentationDetents([.medium,.large]).disabled(busy).interactiveDismissDisabled(busy)
        }
    }
}
