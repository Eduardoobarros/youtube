import SwiftUI

struct ContentView: View {
    let store: WebViewStore
    @State private var query = ""
    @State private var searchFocused = false
    @AppStorage("tema") private var theme = Theme.system

    var body: some View {
        YouTubeWebView(store: store)
            .ignoresSafeArea(.container, edges: store.cinemaMode ? .all : [])
            .background(store.isWatch ? Color.black : Color.clear)
            .frame(minWidth: 960, minHeight: 560)
            .navigationTitle("YouTube")
            .toolbar(store.cinemaMode ? .hidden : .visible, for: .windowToolbar)
            .toolbar { toolbarContent }
            .searchable(text: $query, isPresented: $searchFocused, placement: .toolbar, prompt: "Buscar no YouTube")
            .onSubmit(of: .search) {
                store.search(query)
                searchFocused = false
            }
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
            HStack(spacing: 2) {
                ForEach(YTTab.allCases) { tab in
                    TabPill(title: tab.title, selected: store.currentTab == tab) { store.open(tab) }
                }
            }
            .padding(.horizontal, 4)
            .fixedSize()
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
