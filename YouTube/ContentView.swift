import SwiftUI

struct ContentView: View {
    let store: WebViewStore
    @State private var query = ""
    @FocusState private var searchFocused: Bool

    var body: some View {
        YouTubeWebView(store: store)
            .ignoresSafeArea(.container, edges: store.cinemaMode ? .all : [])
            .background(store.isWatch ? Color.black : Color.clear)
            .frame(minWidth: 820, minHeight: 520)
            .navigationTitle("YouTube")
            .toolbar(store.cinemaMode ? .hidden : .visible, for: .windowToolbar)
            .toolbar { toolbarContent }
            .onChange(of: store.searchFocusRequest) {
                DispatchQueue.main.async { searchFocused = true }
            }
            .onChange(of: searchFocused) {
                if !searchFocused { store.revealToolbar = false }
            }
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
            Picker("Seção", selection: tabBinding) {
                ForEach(YTTab.allCases) { tab in
                    Text(tab.title).tag(Optional(tab))
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
        }

        ToolbarItemGroup(placement: .primaryAction) {
            TextField("Buscar no YouTube", text: $query, prompt: Text("Buscar no YouTube"))
                .textFieldStyle(.roundedBorder)
                .frame(width: 220)
                .focused($searchFocused)
                .onSubmit {
                    store.search(query)
                    searchFocused = false
                }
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
            .help("Conta")
        } else {
            Button("Fazer login") { store.signIn() }
                .help("Fazer login com sua conta Google")
        }
    }

    private var tabBinding: Binding<YTTab?> {
        Binding(
            get: { store.currentTab },
            set: { if let tab = $0 { store.open(tab) } }
        )
    }
}
