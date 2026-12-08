# Como funciona o painel de música

Este é um guia para ler e alterar o código que construímos. Comece por ele e
abra os arquivos na ordem indicada. Os comentários no código explicam os detalhes
junto de cada bloco. A interface usa QML; as funções e expressões usam JavaScript.

## 1. Mapa dos arquivos

| Arquivo, relativo ao repositório | Responsabilidade |
| --- | --- |
| `shell.qml` | Ponto de entrada: instancia o painel de música. |
| `panels/music/MusicPanel.qml` | Estado da janela, IPC, animação e interface. |
| `panels/music/MusicService.qml` | Players MPRIS, seleção, comandos e dados da pill. |
| `panels/music/selection.js` | Regra pura de seleção automática/manual. |
| `panels/music/MusicIconButton.qml` | Botão com SVG, tooltip, foco e aparência do GTK. |
| `components/PanelSlider.qml` | Aparência do trilho e alça; a ação fica no painel. |
| `components/PanelButton.qml` | Alternativa genérica de botão de texto; não é usada pelo visual atual da música. |
| `panels/music/adapters/IronbarAdapter.qml` | Publica o estado da barra como Ironvars e classes CSS do Ironbar. |
| `panels/music/adapters/WaybarAdapter.qml` | Serve o JSON da pill da Waybar por um socket local. |
| `theme/Theme.qml` | Cores, fonte do cartão e raiz dos ícones do Adwaita. |
| `bin/hyprmusica` | CLI: inicia o processo, calcula a âncora do clique e chama o IPC. |
| `scripts/music-waybar.py` | Encaminha eventos JSON do serviço para o stdout da Waybar. |
| `scripts/install.sh` | Instala uma versão em um prefixo, para sistemas sem Nix. |
| `package.nix`, `flake.nix` | Pacote Nix e ambiente de desenvolvimento. |
| `panels/music/test_selection.cjs` | Testa a regra de seleção sem abrir aplicativos. |
| `tests/test_music_live.py` | Cria um MPRIS simulado e testa comandos, pill da Waybar e Ironvars. |

## 2. Dois fluxos diferentes: atualização e comando

### Atualização da faixa

```text
Spotify/Firefox/outro aplicativo
    ↓ propriedades e sinais MPRIS no D-Bus da sessão
Quickshell.Services.Mpris
    ↓ objetos MprisPlayer
MusicService
    ├── current/metadados → bindings do MusicPanel → capa, textos e controles
    ├── barState → IronbarAdapter → ironbar var set / style → módulo do Ironbar
    └── pillJson → WaybarAdapter → socket → music-waybar.py → custom/music da Waybar
```

Os adaptadores não escolhem players nem consultam o Spotify. Eles só repassam o
estado produzido pelo serviço, então a barra e o cartão nunca divergem. Cada
adaptador fica ocioso quando a sua barra não está rodando.

### Clique ou ação de teclado

```text
Clique na barra → hyprmusica toggle → IPC music.toggleAt → opened
Clique em play no cartão → music.togglePlaying() → runAction → current.togglePlaying()
Clique do meio na barra → hyprmusica action play-pause → IPC music.action → runAction
```

IPC significa comunicação entre processos: o comando de terminal chega à instância
Quickshell que já está rodando. Ele não cria outra interface por clique.
Abrir/fechar a janela ou escolher um player não manda reproduzir uma faixa.

## 3. Lendo QML sem confundir propriedade com instrução

Um `Scope` agrupa objetos e estado sem desenhar uma superfície. O `id` é uma
referência lexical dentro do componente; `root` e `music` não são nomes globais
compartilhados por todos os arquivos.

```qml
readonly property var players: Mpris.players.values
```

Isto é um **binding**, uma expressão acompanhada pelo QML. Quando suas dependências
notificam mudanças, ela é reavaliada. `readonly` impede substituir a propriedade;
não torna imutáveis os objetos MprisPlayer contidos na lista.

```qml
property var current: null
```

Esta propriedade será atribuída por `updateCurrent()`. Ela guarda o objeto do
player, para acessar `current.trackTitle` ou executar `current.next()`.

```qml
onPlayersChanged: updateCurrent()
```

Este é um **tratador de sinal**. Ele executa código quando `players` muda.
`onClicked`, `onPressedChanged` e `onOpenedChanged` seguem a mesma ideia.

Operadores que aparecem no projeto:

| Expressão | Significado |
| --- | --- |
| `current?.trackTitle` | Acessa somente se o objeto existir. |
| `valor ?? false` | Usa false quando o valor é null ou undefined. |
| `titulo || "Sem faixa"` | Usa o texto alternativo também para string vazia. |
| `!!current` | Converte a presença do objeto em booleano. |
| `player => player.isPlaying` | Função curta que recebe um player. |
| `map(...)` | Transforma cada elemento da lista. |
| `filter(...)` | Mantém os elementos que atendem à condição. |
| `find(...)` | Retorna o primeiro correspondente, ou undefined. |
| `some(...)` / `includes(...)` | Verificam existência de condição/elemento. |
| `...lista` | Insere os elementos de uma lista em outra. |

QML não é Node.js: não há `require` no código de produção. O teste `.cjs` usa Node
só para executar a regra pura de seleção fora do Quickshell. Nem todos os métodos
JavaScript modernos estão disponíveis no motor Qt; por exemplo, substituímos
`trimEnd()` por uma expressão regular depois de detectar isso no teste.

## 4. Seleção e comandos no serviço

`manualPlayerId` vazio significa Automático. Uma opção manual usa `dbusName`, pois
`identity` é o nome visível e pode ser igual em várias instâncias do mesmo app.
A preferência fica em memória; uma recarga da configuração recria esse estado.

`updateCurrent()` transforma os objetos em snapshots `{id, playing}`, chama
`Selection.chooseId()` e encontra o objeto correspondente ao id retornado.
A função de seleção não conhece a interface nem o D-Bus, por isso é fácil testar.

Ordem da regra:

1. Respeita um player manual que ainda exista.
2. Prioriza aplicativos dedicados tocando sobre navegadores tocando.
3. Entre candidatos equivalentes tocando, preserva o atual.
4. Se todos pausarem, mantém o atual enquanto ele existir.
5. Se ele sair, usa o primeiro disponível; sem players, retorna vazio/null.

Quando o manual desconecta, o serviço limpa a preferência antes de escolher.
`Component.onCompleted` faz o cálculo inicial. `onPlayersChanged` cobre entradas e
saídas. `Instantiator` cria um `Connections` para cada player, ouvindo mudanças de
reprodução mesmo quando a lista permanece igual. Não precisamos de polling.

`runAction()` é o ponto único de execução: verifica capacidades e envia comandos
somente a `current`. Os botões também usam essas capacidades em `enabled`, mas a
checagem no serviço protege chamadas externas por IPC.

| Recurso | Unidade/regra |
| --- | --- |
| Seek | Segundos no Quickshell; limitado a 0..duração. |
| Volume | Valor 0..1 do tocador; limitado antes da escrita. |
| Aleatório | Booleano, somente se canControl e shuffleSupported. |
| Repetição | None → Playlist → Track → None. |
| Play/pausa | canTogglePlaying considera o estado atual do player. |

MPRIS no D-Bus usa microssegundos para a posição; o Quickshell faz essa conversão.
Não multiplique os valores de `position`/`length` da interface por um milhão.
O catch trata exceções imediatas de JavaScript. Uma rejeição D-Bus assíncrona pode
ser registrada pelo Quickshell sem passar pelo catch do serviço.

## 5. Janela, foco e geometria

`PanelWindow` cria uma superfície layer-shell sobre as janelas normais. O namespace
`hyprmusica` permite regras específicas do Hyprland para blur/animação.
`ExclusionMode.Ignore` evita reservar espaço/reorganizar os tiles.

O cartão tem 462×370. A superfície tem 470×390 quando há espaço: 4 px transparentes
nas laterais, 16 em cima e 4 embaixo. Essa folga permite animar sem cortar o desenho.
O `Flickable` oferece rolagem se a tela não comportar o cartão. As coordenadas
internas fixas preservam a composição compacta do GTK:

- y=16: seletor/fechar;
- y=66: capa e metadados;
- y=180: controles de reprodução;
- y=234/258: progresso/tempos;
- y=284/294: divisor/rodapé.

A CLI obtém coordenadas lógicas com `hyprctl` e `jq`, considerando escala e
rotação: o monitor sob o cursor, o x do clique relativo a esse monitor e a borda
inferior da barra. A barra é a layer cujo namespace casa com
`HYPRMUSICA_BAR_NAMESPACE`, por padrão `^(ironbar|waybar)`.

O cartão fica centralizado no x do clique, a 12 px das bordas da tela no mínimo.
Como o clique acontece sobre o item da barra, o cartão aparece logo abaixo dele.
Sem coordenadas (IPC `open` ou `toggle` direto), ele fica no centro do monitor.
O mesmo ponto orienta a origem da animação.

Há dois mecanismos de entrada:

- `keyboardFocus`: solicita o teclado enquanto aberto, permitindo usar Esc.
- `HyprlandFocusGrab`: detecta perda do grab/clique fora para fechar.

`focusReady` arma o grab após 45 ms e ignora liberações antigas. O popup do seletor
não deve ser confundido com um clique fora. Esc fecha primeiro o popup e depois,
em uma segunda ação, o painel. Ao fechar, `mask` vira uma região vazia e o teclado
é liberado, mesmo enquanto o desenho ainda está terminando a saída.

## 6. Como a animação funciona

`opened` é a intenção booleana. `reveal` é o progresso visual de 0 a 1, alterado
por `NumberAnimation`. A superfície fica visível quando opened é true **ou** ainda
há progresso/animação; sem isso, a saída seria cortada imediatamente.

Ao mudar opened:

1. Interrompe o movimento anterior no valor atual de reveal.
2. Define o destino para 1 ao abrir ou 0 ao fechar.
3. Calcula duração proporcional à distância restante: base de 280/180 ms.
4. Escolhe OutCubic na entrada e InOutCubic na saída.

`p` limita reveal ao intervalo 0..1. O pequeno `ripple` usa seno para deformar
largura/altura em sentidos opostos e desaparece quando p chega a 1.

- `Scale` expande horizontal/verticalmente a partir da direção da pill.
- `Translate` aproxima o cartão da barra no começo/fim.
- O raio começa maior e termina em 22 px.
- A opacidade do cartão chega a 1 em p=0.4.
- O conteúdo começa depois de p=0.18 e termina de aparecer perto de p=0.83.
- `layer.enabled` compõe o cartão antes de aplicar a transformação durante o movimento.

Uma regra de layer no Hyprland para o namespace `hyprmusica` deve desativar a
animação nativa (`no_anim`), evitando somar um segundo fade ao QML.

## 7. Capa, fundo, ícones e sliders

Há duas imagens da mesma URL. A capa de 96×96 permanece nítida e recebe uma máscara
com raio 14. A fonte do fundo fica escondida e é desenhada pelo `MultiEffect` com
blur forte, opacidade 50% e máscara arredondada. Um véu escuro garante contraste.
A máscara branca preserva pixels; partes transparentes os cortam. `layer.enabled`
fornece a textura da máscara. `autoPaddingEnabled: false` evita o blur fora da janela.

`MusicIconButton` preserva o comportamento de Button e troca background/contentItem.
`primary` desenha o círculo claro; `highlighted` é uma propriedade herdada do Qt,
usada para aleatório/repetição. Não pode ser redeclarada no componente. O SVG vem
do Adwaita, na raiz `Theme.adwaitaRoot`: `/usr/share/icons/Adwaita` fora do Nix e
o `adwaita-icon-theme` do Nixpkgs no pacote. O efeito ajusta seu contraste. `hint` é tooltip e nome acessível.

`PanelSlider` só desenha trilho/alça. Os valores e ações pertencem ao painel.
Durante um arrasto, seu Binding de value é suspenso, evitando que o timer reposicione
a alça. No seek guardamos player, faixa e valor: se a faixa mudar antes de soltar,
não enviamos o valor à faixa nova. `dragValue` evita perder o valor quando o binding
for reativado. O teclado usa onMoved com pressed=false para confirmar imediatamente.

O timer de 500 ms só roda com o painel aberto, tocando e com posição disponível.
Ele emite `positionChanged()` para reler a posição calculada pelo Quickshell. Não
envia Seek e não consulta metadados. Quando pausado/fechado, não precisa rodar.

## 8. Adaptadores de barra

O serviço não conhece nenhuma barra. Cada adaptador em `panels/music/adapters/`
traduz o estado para o formato de uma barra e fica ocioso quando ela não existe.

### Ironbar

O Ironbar não lê JSON de um processo. Em vez disso, o `IronbarAdapter` grava
Ironvars e classes CSS pela CLI do próprio Ironbar:

| Ironvar | Conteúdo |
| --- | --- |
| `music_label` | `Artista - Música`, até 48 caracteres, com markup Pango escapado |
| `music_tooltip` | Faixa, artista, álbum e player, em texto puro |
| `music_state` | `playing`, `paused` ou `stopped` |
| `music_visible` | `true` quando há player, para o `show_if` do módulo |

O adaptador também adiciona ao módulo de nome `hyprmusica` a classe do estado
atual e remove as outras duas. O CSS da barra usa essas classes.

As escritas acontecem só quando `barState` muda. Um único `Process` faz uma
publicação por vez; uma mudança durante a escrita marca `pending` e dispara outra
no fim, sempre com o estado mais recente. Sem o socket
`$XDG_RUNTIME_DIR/ironbar-ipc.sock`, o script termina sem fazer nada.

Ao reiniciar, o Ironbar perde as Ironvars. O adaptador escuta o evento
`openlayer` do Hyprland: quando uma layer `ironbar*` abre, ele espera 750 ms,
até o IPC do Ironbar ficar pronto, e publica de novo.

### Waybar

A Waybar espera JSON em linhas pelo stdout de `custom/music`. O `WaybarAdapter`
publica `pillJson` por um `SocketServer` em
`$XDG_RUNTIME_DIR/hyprmusica-<sessão>.sock`. O nome usa o último trecho da
assinatura do Hyprland para separar sessões. A mesma regra está em
`scripts/music-waybar.py`; altere os dois juntos.

Um assinante novo recebe o snapshot inicial, mesmo sem mudança de faixa.
Depois recebe só mudanças. `write(... + "\n")` delimita mensagens e `flush()`
libera a escrita pendente. O `Connections` do cliente é uma propriedade porque
`Socket` não tem propriedade padrão para filhos anônimos.

`recv()` pode retornar metade de uma mensagem ou várias juntas; `pending` acumula
até a quebra de linha, valida o JSON e emite linhas com flush. Há limite de
64 KiB para um buffer inválido. O cliente observa o socket e o pipe de saída:

- socket fechou: publica indisponibilidade e tenta reconectar;
- Waybar fechou o pipe: encerra, mesmo sem eventos de música;
- Quickshell não existe: chama `hyprmusica ensure`.

O segundo de espera na reconexão não é polling de players, só recuperação do
transporte.

## 9. Como estudar, alterar e depurar

Leia primeiro `MusicPanel.qml` até o `IpcHandler`, depois `MusicService.qml`,
`selection.js` e os adaptadores. Volte à parte visual por último.

| Quer alterar | Procure |
| --- | --- |
| Fonte do cartão | `textFont` em `theme/Theme.qml`. |
| Duração/curva | `onOpenedChanged`. |
| Deformação | `ripple`, `Scale` e `Translate` no card. |
| Posição do cartão | `margins.left` do `PanelWindow`. |
| Cor do fundo/blur | `backgroundArt`, `MultiEffect` e véu escuro. |
| Tamanho/posição da capa | cabeçalho em y=66. |
| Ícones e tooltips | `MusicIconButton` e suas instâncias. |
| Preferência automática | `selection.js`. |
| Ações externas | `IpcHandler` e `bin/hyprmusica`. |
| Texto da barra | `barState` (Ironbar) e `pillJson` (Waybar) no serviço. |

Uma instância rodando direto do repositório recarrega o QML ao salvar. Mudanças
no serviço recriam o estado em memória, então a escolha manual volta a
Automático. O pacote instalado fica no Nix store ou no prefixo do
`install.sh` e só muda com uma nova instalação.

Para desenvolver sem disputar a barra com o daemon da sessão, pare-o antes:

```sh
systemctl --user stop hypr-dotfiles-music.service   # sessão NixOS deste projeto
nix develop                                         # quickshell, jq, node, python
quickshell --no-duplicate --daemonize --path .
bin/hyprmusica status       # sem Nix, a CLI usa o próprio repositório
quickshell log --path . --tail 30 --follow
```

Testes:

```sh
node panels/music/test_selection.cjs   # regra de seleção, sem players reais
python3 tests/test_music_live.py       # requer a instância do repositório rodando
```

O teste ao vivo controla só um player MPRIS descartável. Ele restaura a escolha
anterior no `finally` e fecha o cartão ao terminar. Com o Ironbar ativo, também
verifica as Ironvars. Não use `hyprmusica action` para inspecionar: os comandos
controlam de fato o player selecionado.

Referências das APIs usadas:

- [Quickshell MPRIS](https://quickshell.org/docs/v0.3.2/types/Quickshell.Services.Mpris/MprisPlayer/)
- [SocketServer](https://quickshell.org/docs/v0.3.2/types/Quickshell.Io/SocketServer/)
- [Quickshell Hyprland](https://quickshell.org/docs/v0.3.2/types/Quickshell.Hyprland/Hyprland/)
- [Ironvars](https://github.com/JakeStanger/ironbar/blob/master/docs/Ironvars.md)
- [MultiEffect](https://doc.qt.io/qt-6/qml-qtquick-effects-multieffect.html)
