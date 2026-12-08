# Como funciona o painel de música

Este é um guia para ler e alterar o código que construímos. Comece por ele e
abra os arquivos na ordem indicada. Os comentários no código explicam os detalhes
junto de cada bloco. A interface usa QML; as funções e expressões usam JavaScript.

## 1. Mapa dos arquivos

| Arquivo, relativo a esta configuração | Responsabilidade |
| --- | --- |
| `shell.qml` | Instancia áudio e música na mesma aplicação Quickshell. |
| `panels/music/MusicPanel.qml` | Estado da janela, IPC, animação e interface. |
| `panels/music/MusicService.qml` | Players MPRIS, seleção, comandos e dados da pill. |
| `panels/music/selection.js` | Regra pura de seleção automática/manual. |
| `panels/music/MusicIconButton.qml` | Botão com SVG, tooltip, foco e aparência do GTK. |
| `components/PanelSlider.qml` | Aparência do trilho e alça; a ação fica no painel. |
| `components/PanelButton.qml` | Alternativa genérica de botão de texto; não é usada pelo visual atual da música. |
| `launch.sh` | Recebe a ação da Waybar, encontra a instância e chama o IPC. |
| `scripts/anchor.py` | Descobre monitor, cursor e borda inferior da Waybar. |
| `scripts/music-waybar.py` | Encaminha eventos JSON do serviço para o stdout da Waybar. |
| `panels/music/test_selection.cjs` | Testa a regra de seleção sem abrir aplicativos. |
| `tests/test_music_live.py` | Cria um MPRIS simulado e testa os comandos/integracão. |

## 2. Dois fluxos diferentes: atualização e comando

### Atualização da faixa

```text
Spotify/Firefox/outro aplicativo
    ↓ propriedades e sinais MPRIS no D-Bus da sessão
Quickshell.Services.Mpris
    ↓ objetos MprisPlayer
MusicService
    ├── current/metadados → bindings do MusicPanel → capa, textos e controles
    └── pillJson → SocketServer → music-waybar.py → stdout → custom/music da Waybar
```

O Python da Waybar não escolhe players nem consulta o Spotify. Ele apenas mantém
uma conexão local e repassa as mensagens produzidas pelo serviço. Isso impede
que a pill e o painel tenham seleções diferentes.

A interface GTK antiga não participa desse fluxo. Seus arquivos foram preservados
para reversão; o novo painel não importa seu backend.

### Clique ou ação de teclado

```text
Clique na pill → launch.sh music toggle → IPC music.toggleAt → opened
Clique em play → music.togglePlaying() → runAction → current.togglePlaying()
Clique do meio na pill → launch.sh music play-pause → IPC music.action → runAction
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
`hypr-quickshell-music` permite regras específicas do Hyprland para blur/animação.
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

O lançador obtém coordenadas lógicas com `anchor.py`, considerando escala/rotação.
A música fica centralizada no monitor do clique. O ponto horizontal do clique
orienta a animação; não determina a posição final do cartão.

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

A regra `quickshell-panel-animation` no Hyprland desativa sua animação nativa
somente nos painéis de áudio/música, evitando somar um segundo fade ao QML.

## 7. Capa, fundo, ícones e sliders

Há duas imagens da mesma URL. A capa de 96×96 permanece nítida e recebe uma máscara
com raio 14. A fonte do fundo fica escondida e é desenhada pelo `MultiEffect` com
blur forte, opacidade 50% e máscara arredondada. Um véu escuro garante contraste.
A máscara branca preserva pixels; partes transparentes os cortam. `layer.enabled`
fornece a textura da máscara. `autoPaddingEnabled: false` evita o blur fora da janela.

`MusicIconButton` preserva o comportamento de Button e troca background/contentItem.
`primary` desenha o círculo claro; `highlighted` é uma propriedade herdada do Qt,
usada para aleatório/repetição. Não pode ser redeclarada no componente. O SVG vem
do Adwaita instalado e o efeito ajusta seu contraste. `hint` é tooltip e nome acessível.

`PanelSlider` só desenha trilho/alça. Os valores e ações pertencem ao painel.
Durante um arrasto, seu Binding de value é suspenso, evitando que o timer reposicione
a alça. No seek guardamos player, faixa e valor: se a faixa mudar antes de soltar,
não enviamos o valor à faixa nova. `dragValue` evita perder o valor quando o binding
for reativado. O teclado usa onMoved com pressed=false para confirmar imediatamente.

O timer de 500 ms só roda com o painel aberto, tocando e com posição disponível.
Ele emite `positionChanged()` para reler a posição calculada pelo Quickshell. Não
envia Seek e não consulta metadados. Quando pausado/fechado, não precisa rodar.

## 8. Por que há socket e um pequeno Python

A Waybar espera JSON em linhas pelo stdout de `custom/music`. O Quickshell mantém
`pillJson` como binding e o publica por SocketServer, usando um socket Unix dentro
de XDG_RUNTIME_DIR. O nome inclui o último trecho da assinatura Hyprland para
separar sessões. A mesma regra está no cliente Python; altere os dois juntos.

Um assinante novo recebe o snapshot inicial, mesmo sem uma mudança de faixa.
Depois recebe somente mudanças. `write(... + "\n")` delimita mensagens e `flush()`
libera a escrita pendente. O Connections do cliente é uma propriedade porque
Socket não tem uma propriedade padrão para receber filhos anônimos.

`recv()` pode retornar metade de uma mensagem ou várias juntas; `pending` acumula
até newline, valida JSON e emite linhas com flush. Há limite de 64 KiB para um
buffer inválido. O transporte observa o socket e o pipe de saída com poll:

- socket fechou: publica indisponibilidade e tenta reconectar;
- Waybar fechou o pipe: encerra, mesmo sem eventos de música;
- Quickshell não existe: chama launch.sh music ensure para iniciar uma instância.

O segundo de espera na reconexão não é polling de players. É apenas recuperação
do transporte. O painel continua usando MPRIS nativo; não precisa do Python GTK.

## 9. Como estudar, alterar e depurar

Leia primeiro `MusicPanel.qml` até o IpcHandler, depois `MusicService.qml` e
`selection.js`. Volte à parte visual por último. Para experimentar:

| Quer alterar | Procure |
| --- | --- |
| Fonte | textFont em MusicPanel. |
| Duração/curva | onOpenedChanged. |
| Deformação | ripple, Scale e Translate no card. |
| Cor do fundo/blur | backgroundArt, MultiEffect e véu escuro. |
| Tamanho/posição da capa | cabeçalho em y=66. |
| Ícones e tooltips | MusicIconButton e suas instâncias. |
| Preferência automática | selection.js. |
| Ações externas | IpcHandler e launch.sh. |
| Texto da pill | pillJson no serviço. |

Os arquivos QML recarregam ao salvar. Mudanças no serviço recriam o estado em
memória, então a preferência manual pode voltar a Automático. Mudanças no Python
que a Waybar executa exigem reiniciar esse processo/recarregar a barra.

```sh
# Observar o estado sem mudar a reprodução:
quickshell ipc -p ~/.config/quickshell/leogouveia call music status

# Ver erros de execução, console.log e console.warn:
quickshell log -p ~/.config/quickshell/leogouveia --tail 30 --follow

# Abrir e fechar pelo mesmo caminho da Waybar:
sh ~/.config/quickshell/leogouveia/launch.sh music open
sh ~/.config/quickshell/leogouveia/launch.sh music close

# Testar seleção pura e integração com tocador simulado:
node ~/.config/quickshell/leogouveia/panels/music/test_selection.cjs
python3 ~/.config/quickshell/leogouveia/tests/test_music_live.py
```

O teste de integração controla só o player descartável de nome próprio; ele
restaura a escolha anterior no finally e fecha o painel ao terminar. Não use os
comandos action para inspecionar: eles de fato controlam o player selecionado.

Referências das APIs usadas:

- [Quickshell MPRIS](https://quickshell.org/docs/v0.3.0/types/Quickshell.Services.Mpris/MprisPlayer/)
- [SocketServer](https://quickshell.org/docs/v0.3.0/types/Quickshell.Io/SocketServer/)
- [MultiEffect](https://doc.qt.io/qt-6/qml-qtquick-effects-multieffect.html)
