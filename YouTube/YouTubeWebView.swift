import SwiftUI
import WebKit

/// Exibe o WKWebView mantido pelo WebViewStore.
struct YouTubeWebView: NSViewRepresentable {
    let store: WebViewStore

    func makeNSView(context: Context) -> WKWebView { store.webView }
    func updateNSView(_ nsView: WKWebView, context: Context) {}
}
