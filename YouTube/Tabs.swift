import Foundation

/// Abas fixas da barra superior.
enum YTTab: Int, CaseIterable, Identifiable {
    case subscriptions, watchLater, history, playlists, channels

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .subscriptions: "Inscrições"
        case .watchLater: "Assistir mais tarde"
        case .history: "Histórico"
        case .playlists: "Playlists"
        case .channels: "Canais"
        }
    }

    var path: String {
        switch self {
        case .subscriptions: "/feed/subscriptions"
        case .watchLater: "/playlist?list=WL"
        case .history: "/feed/history"
        case .playlists: "/feed/playlists"
        case .channels: "/feed/channels"
        }
    }

    var url: URL { URL(string: "https://www.youtube.com" + path)! }

    /// Aba correspondente a uma URL (nil se a URL não for de nenhuma aba).
    init?(url: URL?) {
        guard let url, YT.isYouTube(url.host) else { return nil }
        let comps = URLComponents(url: url, resolvingAgainstBaseURL: false)
        switch url.path {
        case "/feed/subscriptions": self = .subscriptions
        case "/feed/history": self = .history
        case "/feed/playlists": self = .playlists
        case "/feed/channels": self = .channels
        case "/playlist" where comps?.queryItems?.first(where: { $0.name == "list" })?.value == "WL":
            self = .watchLater
        default: return nil
        }
    }
}

/// Utilidades de URL/host.
enum YT {
    static let home = YTTab.subscriptions.url

    static let loginURL = URL(string: "https://accounts.google.com/ServiceLogin?service=youtube&continue=https://www.youtube.com/signin?action_handle_signin=true%26next=%2Ffeed%2Fsubscriptions")!
    static let logoutURL = URL(string: "https://www.youtube.com/logout")!

    static func searchURL(_ query: String) -> URL? {
        var c = URLComponents(string: "https://www.youtube.com/results")!
        c.queryItems = [URLQueryItem(name: "search_query", value: query)]
        return c.url
    }

    private static func host(_ value: String?, isOrUnder domain: String) -> Bool {
        guard let h = value?.lowercased() else { return false }
        return h == domain || h.hasSuffix("." + domain)
    }

    static func isYouTube(_ value: String?) -> Bool {
        host(value, isOrUnder: "youtube.com")
    }

    /// Domínios que podem ser navegados dentro do app (YouTube, login do Google, CDNs).
    static func isAllowedInApp(_ h: String?) -> Bool {
        guard let h = h?.lowercased() else { return false }
        let domains = ["youtube.com", "youtu.be", "youtube-nocookie.com", "google.com",
                       "gstatic.com", "googleusercontent.com", "ggpht.com", "ytimg.com"]
        if domains.contains(where: { host(h, isOrUnder: $0) }) { return true }
        // Domínios de país do Google usados no login (ex.: accounts.google.com.br).
        return h.range(of: #"(^|\.)google\.(com?\.)?[a-z]{2}$"#, options: .regularExpression) != nil
    }

    /// youtube.com/ (home de recomendações).
    static func isRoot(_ url: URL) -> Bool {
        isYouTube(url.host) && (url.path.isEmpty || url.path == "/")
    }

    static func isWatch(_ url: URL?) -> Bool {
        guard let url else { return false }
        return isYouTube(url.host) && url.path == "/watch"
    }

    /// /shorts/<id> → /watch?v=<id>
    static func shortsReplacement(_ url: URL) -> URL? {
        guard isYouTube(url.host) else { return nil }
        let parts = url.path.split(separator: "/")
        guard parts.count >= 2, parts[0] == "shorts" else { return nil }
        return URL(string: "https://www.youtube.com/watch?v=\(parts[1])")
    }

    /// youtube.com/redirect?q=<url> → <url> (links externos em descrições).
    static func redirectTarget(_ url: URL) -> URL? {
        guard isYouTube(url.host), url.path == "/redirect",
              let q = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first(where: { $0.name == "q" })?.value
        else { return nil }
        return URL(string: q)
    }
}
