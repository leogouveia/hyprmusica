# Plano do HyprMúsica

Widget de música para o Hyprland. Mostra o que está tocando na barra e abre
um cartão com capa e controles para qualquer player MPRIS. A referência
visual e funcional é a extensão GNOME
[Now Playing Card](https://github.com/epogonii/nowplaying-card).

## Origem

O código veio de `leogouveia/dotfiles`, branch `main`, commit
`68372b3e463608d9ab289d07b55023a32c840f72`, pasta
`.config/quickshell/leogouveia`. Foram trazidos o painel de música, os
componentes, o tema, a documentação e os testes. O painel de áudio ficou de
fora. O primeiro commit deste repositório guarda os arquivos sem alteração.

Lá o widget funcionava com Waybar no Arch/CachyOS. Aqui o alvo é o
Hyprland 0.57 no NixOS, com Ironbar 0.19.1.

## Divisão entre projeto e configuração

| Fica neste repositório | Fica em `~/.config/hypr` |
| --- | --- |
| QML do serviço e do cartão | Widgets do Ironbar em `ironbar/config.corn` e estilo em `ironbar/style.css` |
| CLI `hyprmusica` (abrir, fechar, ações, estado) | `layer_rule` de blur e animação em `appearance.lua` |
| Adaptadores de barra (Ironbar e Waybar) | Início do daemon em `scripts/start-services` |
| `package.nix`, `flake.nix`, testes e documentação | Versão fixada do projeto em `runtime.nix` |

O `~/.config/hypr` recebe só o pacote construído pelo Nix, em `.runtime/bin`,
e não guarda cópia do código.

### Como o `runtime.nix` consome o projeto

O projeto expõe um `package.nix` no formato do `callPackage`. O
`runtime.nix` busca uma revisão fixa do repositório e constrói com o mesmo
Nixpkgs das outras ferramentas da sessão:

```nix
hyprmusicaSrc = builtins.fetchGit {
  url = "git@github.com:leogouveia/hyprmusica.git";
  rev = "<commit>";
};
hyprmusica = pkgs.callPackage "${hyprmusicaSrc}/package.nix" { };
```

Para testar uma versão local sem commit, o `runtime.nix` aceita um caminho:

```bash
nix-build runtime.nix --out-link .runtime \
  --arg hyprmusicaSrc ~/Projects/hyprland/hyprmusica
```

O `flake.nix` reutiliza o `package.nix` para `nix build` e `nix develop`
dentro do projeto. Atualizar a sessão consiste em trocar o `rev` e
reconstruir o `.runtime`.

A mesma estrutura serve para o HyprGuia. Hoje o `~/.config/hypr` guarda uma
cópia do código dele em `hyprguia-src`. Migrá-lo fica para uma etapa
posterior, fora deste plano.

## Arquitetura

```
MPRIS (D-Bus)
  └─ Quickshell.Services.Mpris
       └─ MusicService.qml ─────────────┬─ MusicPanel.qml (cartão)
            │ estado da barra           │
            ├─ adaptador Ironbar ── ironbar var set music_* ── widgets do Ironbar
            └─ adaptador Waybar ─── socket JSON ── custom/music (máquina Arch)
Ironbar (cliques) ── hyprmusica <ação> ── IPC do Quickshell ── MusicService
```

Um único processo Quickshell mantém o modelo MPRIS. A barra e o cartão
controlam sempre o mesmo player. A regra de seleção continua em
`selection.js`: escolha manual, depois app dedicado tocando, depois
navegador tocando, depois o último player disponível.

### Barra do Ironbar

```
 ▃▇▅  Kove - Into the Fire
```

- **Conteúdo:** o equalizador seguido de `Artista - Música`, cortado no fim.
  O tooltip mostra a faixa, o álbum e o nome do player.
- **Sem botões de transporte:** anterior, reproduzir/pausar e próxima ficam
  no cartão.
- **Mouse:** o clique esquerdo abre o cartão, a roda troca de faixa e o
  clique do meio pausa ou retoma.
- **Pausado:** o equalizador para e o texto fica atenuado.
- **Sem player:** o módulo fica oculto.

O daemon publica estas Ironvars sempre que o estado muda, sem polling:

| Ironvar | Conteúdo |
| --- | --- |
| `music_label` | `Artista - Música`, com markup escapado |
| `music_tooltip` | Faixa, artista, álbum e player |
| `music_state` | `playing`, `paused` ou `stopped` |
| `music_visible` | `true` quando há player |

O adaptador só publica quando o socket IPC do Ironbar existe. O adaptador da
Waybar continua disponível para a máquina Arch.

### Equalizador

A primeira versão usa a **opção A**: três barras desenhadas como `box`, com
`@keyframes` em CSS ativos apenas na classe `playing`. Ela não captura áudio,
e o texto e as formas continuam nítidos com escala 1,5.

| Opção | Funcionamento | Reage ao som | Custo |
| --- | --- | --- | --- |
| A | Animação CSS no Ironbar | Não | Quase nenhum |
| B | `cava` com 3 barras, saída ASCII crua, cerca de 20 fps, convertida para `▁▂▃▄▅▆▇█` | Sim | Baixo |
| C | Porta do `spectrum.js` (GStreamer `pulsesrc` e FFT própria) com 3 bandas | Sim | Médio no Nix, licença GPL-2.0 |

O `spectrum.js` abre a captura como `node.passive`. Assim a saída pode
suspender e um fone Bluetooth troca de dispositivo normalmente (issue #18
da extensão). A opção B só entra depois de confirmar que o `cava` faz a
captura passiva no PipeWire. Se não fizer, a opção C passa a ser a escolha
para áudio real.

### Cartão

O cartão segue o `MusicPanel.qml` atual: 462 × 370, capa de 96 px, fundo
desfocado derivado da capa, seletor de player, progresso com seek ao soltar,
volume, aleatório e repetição, e animação de 280/180 ms a partir do clique.
Abre logo abaixo do item clicado na barra, centralizado no ponto do clique e
limitado às bordas da tela.

## Adaptações para NixOS e Ironbar

1. **Pacote**
   - Criar `package.nix`: copia o QML para `$out/share/hyprmusica`, roda os
     testes de seleção com Node e cria o executável `hyprmusica`.
   - Criar `flake.nix` sobre o `package.nix`, com `devShell` contendo
     Quickshell, Node e Python com PyGObject para os testes.
2. **Ícones**
   - `MusicIconButton.qml` lê `file:///usr/share/icons/Adwaita/...`, que não
     existe no NixOS.
   - O build substitui esse caminho pelo `adwaita-icon-theme` do Nixpkgs.
3. **Fonte**
   - O cartão usa `CaskaydiaCove Nerd Font Propo`. A fonte está instalada
     aqui, mas o nome vira uma propriedade do `Theme.qml`, para seguir a
     fonte da barra quando necessário.
4. **Lançador**
   - `launch.sh` vira `bin/hyprmusica`, em bash, com os subcomandos
     `daemon`, `toggle`, `open`, `close`, `action <nome>`, `status` e `stop`.
   - O executável aponta para o Quickshell do Nix por caminho absoluto.
5. **Âncora**
   - `anchor.py` vira bash com `jq`, porque esta máquina não tem `python3`.
   - O namespace da barra passa a ser configurável, com `ironbar` como padrão.
     A `waybar` continua aceita.
   - Hoje o espaço reservado no topo é de 46 px nos dois monitores.
6. **Entrada**
   - `shell.qml` passa a instanciar apenas o `MusicPanel`.
   - O namespace da superfície muda de `hypr-quickshell-music` para
     `hyprmusica`.
7. **Adaptadores de barra**
   - Separar em `panels/music/adapters/` a publicação para o Ironbar
     (`Process` chamando `ironbar var set`) e o `SocketServer` da Waybar.
8. **Testes**
   - `test_selection.cjs` roda no build.
   - `test_music_live.py` roda no `nix develop`. Ele cria um MPRIS descartável
     e não toca nos players reais.
   - Acrescentar um teste do adaptador Ironbar: as Ironvars mudam ao trocar
     de faixa e de estado.

## Etapas

Concluídas em 08/12/2026: etapas 1 a 4. A sessão usa a revisão `063d141`.
Pendentes: etapa 5 (documentação) e, se desejado, a etapa 6.

1. **Estrutura**
   - `package.nix`, `flake.nix` e `bin/hyprmusica`.
   - Remoção do painel de áudio do `shell.qml` e caminho dos ícones resolvido
     no Nix.
   - O `nix build` produz o executável e o cartão abre manualmente.
2. **Adaptador Ironbar**
   - Publicação das Ironvars e âncora em bash.
   - Teste com `ironbar var get music_label` enquanto o Spotify toca.
3. **Integração em `~/.config/hypr`**
   - `runtime.nix` com revisão fixa e `start-services` iniciando
     `hyprmusica daemon`.
   - Widgets da barra em `config.corn` e estilo em `style.css`.
   - `layer_rule` do namespace `hyprmusica` em `appearance.lua`.
   - README do Hyprland atualizado.
4. **Equalizador A**
   - Três `box` com classe `playing` e `@keyframes`.
   - Confirmar se o GTK 4.24 anima `min-height`. Caso não anime, usar
     `transform: scaleY()`.
5. **Documentação**
   - README do projeto reescrito para NixOS e Ironbar, com a Waybar como
     adaptador alternativo.
   - `docs/music-panel.md` atualizado.
6. **Opcional: equalizador B ou C**
   - Verificar a captura passiva do `cava`.
   - Implementar como `hyprmusica eq`, que imprime glifos para um `label` do
     Ironbar em modo `watch`.

## Critérios de aceitação

- A barra mostra `Artista - Música` e acompanha a troca de faixa sem atraso
  perceptível.
- Os gestos do mouse na barra e os controles do cartão agem sobre o mesmo
  player.
- Com dois players abertos, a seleção segue `selection.js`. A escolha manual
  no cartão também vale para a barra.
- O módulo some quando nenhum player está aberto.
- O cartão abre no monitor do clique, fecha com Esc, clique fora ou ×, e
  mantém a animação.
- Com escala 1,5, o texto, os ícones e a capa aparecem nítidos.
- Fechar o Spotify não deixa erro nem estado antigo na barra.
- Sem música, o daemon fica ocioso, sem polling de metadados.
- O `~/.config/hypr` não contém código do widget, apenas configuração e a
  revisão fixada no `runtime.nix`.

## Decisões pendentes

- Nome final do projeto. Ele aparece no repositório, no executável, no
  namespace e nas Ironvars.
- Visibilidade do repositório no GitHub. A proposta é privado, como o
  `dotfiles`.
- Se o equalizador deve reagir ao som (opções B ou C) depois da versão A.
