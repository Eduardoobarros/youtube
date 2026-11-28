import SwiftUI

struct ContentView: View {
    let store: WebViewStore
    @State private var query = ""
    @FocusState private var searchFocused: Bool
    @AppStorage("tema") private var theme = Theme.system

    var body: some View {
        YouTubeWebView(store: store, cinemaMode: store.cinemaMode)
            .ignoresSafeArea(.container, edges: .top)
            .background(store.isWatch ? Color.black : Color.clear)
            .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
            .frame(minWidth: 960, minHeight: 560)
            .navigationTitle("YouTube")
            .toolbar(store.cinemaMode ? .hidden : .visible, for: .windowToolbar)
            .toolbar { toolbarContent }
            .onChange(of: store.searchFocusRequest) {
                DispatchQueue.main.async { searchFocused = true }
            }
            .onChange(of: searchFocused) {
                if !searchFocused { store.revealToolbar = false }
            }
            .onAppear { theme.apply() }
            .onChange(of: theme) { theme.apply() }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItemGroup(placement: .navigation) {
            Button { store.goBack() } label: { Label("Voltar", systemImage: "chevron.left") }
                .disabled(!store.canGoBack)
                .help("Voltar")
            Button { store.goForward() } label: { Label("Avançar", systemImage: "chevron.right") }
                .disabled(!store.canGoForward)
                .help("Avançar")
        }

        ToolbarItem(placement: .principal) {
            HStack(spacing: 0) {
                let tabs = YTTab.allCases
                ForEach(Array(tabs.enumerated()), id: \.element) { index, tab in
                    if index > 0 {
                        // Divisória fina só entre abas não selecionadas, como na referência.
                        let hidden = store.currentTab == tab || store.currentTab == tabs[index - 1]
                        Rectangle()
                            .fill(Color.primary.opacity(hidden ? 0 : 0.12))
                            .frame(width: 1, height: 14)
                    }
                    TabPill(title: tab.title, selected: store.currentTab == tab) { store.open(tab) }
                }
            }
            .padding(.horizontal, 4)
            .fixedSize()
        }

        ToolbarItem(placement: .primaryAction) {
            Button { store.toggleWindowFullscreen() } label: {
                Label("Tela cheia", systemImage: "display")
            }
            .help("Tela cheia")
        }

        ToolbarItem(placement: .primaryAction) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Buscar no YouTube", text: $query)
                    .textFieldStyle(.plain)
                    .focused($searchFocused)
                    .onSubmit {
                        store.search(query)
                        searchFocused = false
                    }
            }
            .padding(.horizontal, 10)
            .frame(width: 300)
        }

        ToolbarItemGroup(placement: .primaryAction) {
            Button { theme = theme.toggled } label: {
                Label("Tema", systemImage: theme.isDark ? "sun.max" : "moon")
            }
            .help(theme.isDark ? "Tema claro" : "Tema escuro")
            accountButton
        }
    }

    @ViewBuilder
    private var accountButton: some View {
        if store.isLoggedIn {
            Menu {
                Button("Trocar de conta") { store.signIn() }
                Divider()
                Button("Sair") { store.signOut() }
            } label: {
                Label("Conta", systemImage: "person.crop.circle")
            }
            .menuIndicator(.hidden)
            .help("Conta")
        } else {
            Button { store.signIn() } label: {
                Label("Entrar", systemImage: "person.crop.circle.badge.plus")
            }
            .help("Fazer login com sua conta Google")
        }
    }
}

/// Aba em formato de pílula, como na referência: a selecionada ganha fundo cinza.
private struct TabPill: View {
    let title: String
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: selected ? .medium : .regular))
                .foregroundStyle(.primary)
                .padding(.horizontal, 11)
                .padding(.vertical, 5)
                .background(
                    Capsule().fill(Color.primary.opacity(selected ? 0.1 : (hovering ? 0.05 : 0)))
                )
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: selected)
    }
}

/// Tema do app. O YouTube segue o tema do sistema por padrão, então muda junto.
enum Theme: String {
    case system, light, dark

    var isDark: Bool {
        switch self {
        case .dark: true
        case .light: false
        case .system: NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        }
    }

    var toggled: Theme { isDark ? .light : .dark }

    func apply() {
        switch self {
        case .system: NSApp.appearance = nil
        case .light: NSApp.appearance = NSAppearance(named: .aqua)
        case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }
}
