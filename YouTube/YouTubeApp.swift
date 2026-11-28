import SwiftUI

@main
struct YouTubeApp: App {
    @State private var store = WebViewStore()

    var body: some Scene {
        Window("YouTube", id: "main") {
            ContentView(store: store)
        }
        .defaultSize(width: 1200, height: 800)
        .windowToolbarStyle(.unifiedCompact(showsTitle: false))
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(replacing: .printItem) {}
            CommandMenu("Navegar") {
                ForEach(Array(YTTab.allCases.enumerated()), id: \.element) { index, tab in
                    Button(tab.title) { store.open(tab) }
                        .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command)
                }
                Divider()
                Button("Voltar") { store.goBack() }
                    .keyboardShortcut("[", modifiers: .command)
                Button("Avançar") { store.goForward() }
                    .keyboardShortcut("]", modifiers: .command)
                Button("Recarregar") { store.reload() }
                    .keyboardShortcut("r", modifiers: .command)
                Divider()
                Button("Buscar") { store.focusSearch() }
                    .keyboardShortcut("l", modifiers: .command)
                Divider()
                Button("Picture-in-Picture") { store.pictureInPicture() }
                    .keyboardShortcut("p", modifiers: [.command, .shift])
                Button("Tela cheia do player") { store.togglePlayerFullscreen() }
                Button("Tela cheia da janela") { store.toggleWindowFullscreen() }
                    .keyboardShortcut("f", modifiers: [.command, .control])
            }
        }
    }
}
