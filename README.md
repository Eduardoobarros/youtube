# YouTube (cliente limpo para Mac)

App pessoal para macOS 26 ou mais recente: o youtube.com dentro de uma janela nativa, sem Shorts, sem a home de recomendações e sem comentários. Abre direto em **Inscrições**.

## Como rodar

**Pelo Xcode:** abra `YouTube.xcodeproj` e aperte ⌘R.

**Pelo Terminal** (compila e instala em `~/Applications`):

```bash
cd ~/Documents/youtube && xcodebuild -project YouTube.xcodeproj -scheme YouTube -configuration Release -derivedDataPath build build && rm -rf ~/Applications/YouTube.app && mkdir -p ~/Applications && cp -R build/Build/Products/Release/YouTube.app ~/Applications/ && open ~/Applications/YouTube.app
```

Na primeira vez, clique em **Fazer login** dentro do app e entre com sua conta Google. O login fica salvo.

## Atalhos

| Atalho | Ação |
|---|---|
| ⌘1 … ⌘5 | Inscrições, Assistir mais tarde, Histórico, Playlists, Canais |
| ⌘L | Buscar |
| ⌘[ / ⌘] | Voltar / avançar |
| ⌘R | Recarregar |
| Espaço / K | Play / pause |
| ← / → | Voltar / avançar 5 s |
| F | Tela cheia |
| M | Mudo |
| P ou ⌘⇧P | Picture-in-Picture |
| Esc | Sai do vídeo (volta para a lista) |

## Como funciona

- `YouTube/*.swift`: janela SwiftUI com abas nativas e um `WKWebView` que guarda os cookies do login.
- `YouTube/Resources/clean.css` e `clean.js`: injetados em toda página do YouTube. Escondem Shorts, recomendações, comentários e a barra lateral, e põem o player em modo cinema.
- A home (`/`) é redirecionada para Inscrições e links `/shorts/…` abrem como vídeo normal.

Se o YouTube mudar o layout e algo reaparecer, os seletores a ajustar estão em `clean.css` e `clean.js`.

Não bloqueia anúncios e não baixa vídeos: é o site oficial, só reorganizado.
