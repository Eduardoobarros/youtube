import SwiftUI
import WebKit

/// Exibe o WKWebView mantido pelo WebViewStore. A página passa por baixo da barra
/// (como no Safari): o recuo do conteúdo é a altura da barra, e zero no modo cinema.
struct YouTubeWebView: NSViewRepresentable {
    let store: WebViewStore
    let cinemaMode: Bool

    func makeNSView(context: Context) -> WKWebView { store.webView }

    func updateNSView(_ nsView: WKWebView, context: Context) {
        context.coordinator.observe(nsView.window)
        let cinema = cinemaMode
        DispatchQueue.main.async { Self.updateInsets(nsView, cinema: cinema) }
    }

    func makeCoordinator() -> Coordinator { Coordinator(store: store) }

    static func updateInsets(_ webView: WKWebView, cinema: Bool) {
        guard let window = webView.window, let content = window.contentView else { return }
        let top = cinema ? 0 : max(0, content.bounds.height - window.contentLayoutRect.maxY)
        if webView.obscuredContentInsets.top != top {
            webView.obscuredContentInsets = NSEdgeInsets(top: top, left: 0, bottom: 0, right: 0)
        }
    }

    @MainActor
    final class Coordinator {
        let store: WebViewStore
        private weak var window: NSWindow?
        private var tokens: [NSObjectProtocol] = []

        init(store: WebViewStore) { self.store = store }

        func observe(_ window: NSWindow?) {
            guard let window, window !== self.window else { return }
            self.window = window
            tokens.forEach(NotificationCenter.default.removeObserver)
            let names: [Notification.Name] = [
                NSWindow.didResizeNotification,
                NSWindow.didEnterFullScreenNotification,
                NSWindow.didExitFullScreenNotification,
            ]
            tokens = names.map { name in
                NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated {
                        guard let self else { return }
                        YouTubeWebView.updateInsets(self.store.webView, cinema: self.store.cinemaMode)
                    }
                }
            }
        }
    }
}
