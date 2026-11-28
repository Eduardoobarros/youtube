import AppKit
import Observation
import WebKit
import os

private let log = Logger(subsystem: "YouTube", category: "WebView")

/// Dono do WKWebView: configuração, injeção de scripts, política de navegação
/// e a ponte JS↔Swift (handler "ytc" / window.__ytClean).
@MainActor
@Observable
final class WebViewStore: NSObject {
    static let safariUserAgent =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"

    private(set) var currentURL: URL?
    private(set) var isWatch = false
    private(set) var canGoBack = false
    private(set) var canGoForward = false
    private(set) var isLoggedIn = false
    /// Foto da conta, enviada pelo clean.js.
    private(set) var avatarURL: URL?
    /// Incrementado para pedir foco no campo de busca (⌘L).
    private(set) var searchFocusRequest = 0
    /// Mostra a barra mesmo no modo cinema (ex.: após ⌘L).
    var revealToolbar = false

    var currentTab: YTTab? { YTTab(url: currentURL) }
    /// Modo cinema: barra escondida enquanto assiste.
    var cinemaMode: Bool { isWatch && !revealToolbar }

    @ObservationIgnored let webView: WKWebView
    @ObservationIgnored private var observations: [NSKeyValueObservation] = []
    @ObservationIgnored private var keyMonitor: Any?

    override init() {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.mediaTypesRequiringUserActionForPlayback = []
        config.preferences.isElementFullscreenEnabled = true
        // PiP: no macOS não há API pública em WKWebViewConfiguration
        // (allowsPictureInPictureMediaPlayback é só iOS); o WebKit do macOS já permite
        // PiP via JS (requestPictureInPicture / webkitSetPresentationMode).

        let controller = config.userContentController
        Self.userScripts().forEach(controller.addUserScript)

        webView = WKWebView(frame: .zero, configuration: config)
        webView.customUserAgent = Self.safariUserAgent
        webView.allowsBackForwardNavigationGestures = true
        webView.allowsMagnification = true
        #if DEBUG
        webView.isInspectable = true
        #endif

        super.init()

        controller.add(WeakMessageHandler(self), name: "ytc")
        webView.navigationDelegate = self
        webView.uiDelegate = self

        observations = [
            webView.observe(\.url, options: [.initial, .new]) { [weak self] wv, _ in
                MainActor.assumeIsolated { self?.urlDidChange(wv.url) }
            },
            webView.observe(\.canGoBack, options: [.initial, .new]) { [weak self] wv, _ in
                MainActor.assumeIsolated { self?.canGoBack = wv.canGoBack }
            },
            webView.observe(\.canGoForward, options: [.initial, .new]) { [weak self] wv, _ in
                MainActor.assumeIsolated { self?.canGoForward = wv.canGoForward }
            },
        ]

        installEscapeMonitor()
        webView.load(URLRequest(url: YT.home))
        refreshLoginState()
    }

    // MARK: - Ações (menu/barra)

    func open(_ tab: YTTab) { navigate(to: tab.url) }

    func search(_ query: String) {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, let url = YT.searchURL(q) else { return }
        navigate(to: url)
    }

    func goBack() {
        if webView.canGoBack { webView.goBack() }
        else if isWatch { navigate(to: YT.home) }
    }

    func goForward() { webView.goForward() }
    func reload() { webView.reload() }

    func focusSearch() {
        revealToolbar = true
        searchFocusRequest += 1
    }

    func pictureInPicture() { callClean("pip") }
    func togglePlayerFullscreen() { callClean("toggleFullscreen") }
    func toggleWindowFullscreen() { webView.window?.toggleFullScreen(nil) }

    func signIn() { webView.load(URLRequest(url: YT.loginURL)) }
    func signOut() { webView.load(URLRequest(url: YT.logoutURL)) }

    /// Navegação SPA via window.__ytClean.navigate; recarrega se não houver ponte.
    func navigate(to url: URL) {
        guard YT.isYouTube(webView.url?.host) else {
            webView.load(URLRequest(url: url))
            return
        }
        let arg = Self.jsString(url.absoluteString)
        let js = """
        (function(){var c=window.__ytClean;
        if(c&&typeof c.navigate==='function'){c.navigate(\(arg));return true}return false})()
        """
        webView.evaluateJavaScript(js) { [weak self] result, error in
            MainActor.assumeIsolated {
                if (result as? Bool) != true {
                    if let error { log.debug("navigate via JS falhou: \(error.localizedDescription)") }
                    self?.webView.load(URLRequest(url: url))
                }
            }
        }
    }

    private func callClean(_ method: String) {
        let js = "(function(){var c=window.__ytClean;if(c&&typeof c.\(method)==='function'){c.\(method)();return true}return false})()"
        webView.evaluateJavaScript(js) { result, error in
            if (result as? Bool) != true {
                log.info("__ytClean.\(method, privacy: .public) indisponível \(error?.localizedDescription ?? "", privacy: .public)")
            }
        }
    }

    // MARK: - Estado

    private func urlDidChange(_ url: URL?) {
        guard let url else { return }
        currentURL = url
        setWatch(YT.isWatch(url))
    }

    private func setWatch(_ watch: Bool) {
        if watch != isWatch {
            isWatch = watch
            revealToolbar = false
            applyWindowChrome()
        }
    }

    /// Mensagens do clean.js: {type:"route", url, isWatch}.
    fileprivate func handleMessage(_ body: Any) {
        guard let dict = body as? [String: Any], let s = dict["url"] as? String,
              let url = URL(string: s) else { return }
        if dict["type"] as? String == "avatar" {
            // Só aceita imagens dos CDNs de avatar do Google.
            let host = url.host?.lowercased() ?? ""
            if url.scheme == "https", host.hasSuffix("googleusercontent.com") || host.hasSuffix("ggpht.com") {
                avatarURL = url
                log.notice("foto da conta recebida")
            } else {
                log.notice("foto da conta ignorada: host \(host, privacy: .public)")
            }
            return
        }
        guard dict["type"] as? String == "route" else { return }
        if YT.isRoot(url) { navigate(to: YT.home); return }
        if let watch = YT.shortsReplacement(url) { navigate(to: watch); return }
        currentURL = url
        setWatch(dict["isWatch"] as? Bool ?? YT.isWatch(url))
        refreshLoginState()
    }

    func refreshLoginState() {
        webView.configuration.websiteDataStore.httpCookieStore.getAllCookies { [weak self] cookies in
            let logged = cookies.contains {
                ($0.name == "SAPISID" || $0.name == "LOGIN_INFO") && YT.isYouTube($0.domain.trimmingCharacters(in: CharacterSet(charactersIn: ".")))
            }
            MainActor.assumeIsolated {
                if self?.isLoggedIn != logged { self?.isLoggedIn = logged }
                if !logged { self?.avatarURL = nil }
            }
        }
    }

    /// No modo cinema a barra de título fica transparente e o fundo preto.
    private func applyWindowChrome() {
        guard let window = webView.window else { return }
        window.titlebarAppearsTransparent = isWatch
        window.backgroundColor = isWatch ? .black : .windowBackgroundColor
    }

    /// Esc no modo cinema volta (sem interferir no fullscreen do player nem em campos de texto).
    private func installEscapeMonitor() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask).subtracting([.function, .numericPad])
            guard event.keyCode == 53, flags.isEmpty else { return event }
            let windowID = event.window.map(ObjectIdentifier.init)
            let consumed = MainActor.assumeIsolated { self?.handleEscape(windowID: windowID) ?? false }
            return consumed ? nil : event
        }
    }

    private func handleEscape(windowID: ObjectIdentifier?) -> Bool {
        guard isWatch,
              webView.fullscreenState == .notInFullscreen,
              let window = webView.window, windowID == ObjectIdentifier(window),
              webView.isDescendantOfFirstResponder
        else { return false }
        let js = """
        (function(){var a=document.activeElement;
        if(a&&(a.isContentEditable||/^(INPUT|TEXTAREA|SELECT)$/.test(a.tagName))){a.blur();return false}
        return !(document.fullscreenElement||document.webkitFullscreenElement)})()
        """
        webView.evaluateJavaScript(js) { [weak self] result, _ in
            MainActor.assumeIsolated {
                if (result as? Bool) == true { self?.goBack() }
            }
        }
        return true
    }

    // MARK: - Scripts injetados

    private static func userScripts() -> [WKUserScript] {
        var scripts: [WKUserScript] = []
        if let url = Bundle.main.url(forResource: "clean", withExtension: "css"),
           let css = try? String(contentsOf: url, encoding: .utf8) {
            scripts.append(WKUserScript(source: cssInjector(css), injectionTime: .atDocumentStart, forMainFrameOnly: true))
        } else {
            log.error("clean.css não encontrado no bundle; seguindo sem CSS")
        }
        if let url = Bundle.main.url(forResource: "clean", withExtension: "js"),
           let js = try? String(contentsOf: url, encoding: .utf8) {
            scripts.append(WKUserScript(source: js, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        } else {
            log.error("clean.js não encontrado no bundle; seguindo sem JS")
        }
        return scripts
    }

    /// Gera um script que cria <style id="ytc-style"> e o reinsere se for removido.
    private static func cssInjector(_ css: String) -> String {
        """
        (function(){
          if(!/(^|\\.)youtube\\.com$/.test(location.hostname))return;
          var css=\(jsString(css));
          var headObs=null,observedHead=null;
          function ensure(){
            var root=document.head||document.documentElement;
            if(!root)return;
            var s=document.getElementById('ytc-style');
            if(!s){s=document.createElement('style');s.id='ytc-style';s.textContent=css;root.appendChild(s);}
            if(document.head&&document.head!==observedHead){
              observedHead=document.head;
              if(headObs)headObs.disconnect();
              headObs=new MutationObserver(ensure);
              headObs.observe(observedHead,{childList:true});
            }
          }
          ensure();
          new MutationObserver(ensure).observe(document.documentElement,{childList:true});
          document.addEventListener('DOMContentLoaded',ensure);
        })();
        """
    }

    /// Literal de string JS seguro (JSON).
    private static func jsString(_ s: String) -> String {
        guard let data = try? JSONEncoder().encode(s), let lit = String(data: data, encoding: .utf8) else { return "\"\"" }
        return lit
    }
}

// MARK: - WKNavigationDelegate / WKUIDelegate

extension WebViewStore: WKNavigationDelegate, WKUIDelegate {
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let url = navigationAction.request.url else { return .allow }
        // Subframes (iframes) seguem livres.
        guard navigationAction.targetFrame?.isMainFrame ?? true else { return .allow }

        switch url.scheme?.lowercased() {
        case "http", "https": break
        case "about", "data", "blob", "javascript": return .allow
        default:
            NSWorkspace.shared.open(url)
            return .cancel
        }

        if let target = YT.redirectTarget(url) {
            openExternally(target)
            return .cancel
        }
        if YT.isRoot(url) {
            webView.load(URLRequest(url: YT.home))
            return .cancel
        }
        if let watch = YT.shortsReplacement(url) {
            webView.load(URLRequest(url: watch))
            return .cancel
        }
        if !YT.isAllowedInApp(url.host) {
            NSWorkspace.shared.open(url)
            return .cancel
        }
        return .allow
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        refreshLoginState()
        applyWindowChrome()
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        log.error("WebContent terminou; recarregando")
        webView.reload()
    }

    /// target=_blank / window.open.
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = navigationAction.request.url {
            if let target = YT.redirectTarget(url) {
                openExternally(target)
            } else if YT.isAllowedInApp(url.host) {
                webView.load(URLRequest(url: url))
            } else {
                NSWorkspace.shared.open(url)
            }
        }
        return nil
    }

    private func openExternally(_ url: URL) {
        if YT.isAllowedInApp(url.host) { webView.load(URLRequest(url: url)) }
        else { NSWorkspace.shared.open(url) }
    }
}

// MARK: - Handler fraco (evita ciclo de retenção com WKUserContentController)

private final class WeakMessageHandler: NSObject, WKScriptMessageHandler {
    weak var target: WebViewStore?
    init(_ target: WebViewStore) { self.target = target }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        MainActor.assumeIsolated { target?.handleMessage(message.body) }
    }
}

private extension NSView {
    /// True se o first responder da janela é esta view ou uma subview dela.
    var isDescendantOfFirstResponder: Bool {
        guard let fr = window?.firstResponder as? NSView else { return false }
        return fr === self || fr.isDescendant(of: self)
    }
}
