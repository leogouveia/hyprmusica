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

| Etapa | Situação |
| --- | --- |
| 1. Estrutura | Concluída em 08/12/2026 |
| 2. Adaptador Ironbar | Concluída em 08/12/2026 |
| 3. Integração em `~/.config/hypr` | Concluída em 08/12/2026 |
| 4. Equalizador A | Concluída em 08/12/2026 |
| 5. Documentação | Concluída em 08/12/2026 |
| 6. Equalizador que reage ao som | Opcional, não iniciada |
| 7. Máquina Arch com Waybar | Próxima, depende da máquina Arch |

1. **Estrutura**
   - `package.nix`, `flake.nix` e `bin/hyprmusica`.
   - Remoção do painel de áudio do `shell.qml` e caminho dos ícones resolvido
     no Nix.
   - O `nix build` produz o executável e o cartão abre manualmente.
2. **Adaptador Ironbar**
   - Publicação das Ironvars e âncora em bash.
   - Republicação quando o Ironbar reinicia, pelo evento `openlayer`.
3. **Integração em `~/.config/hypr`**
   - `runtime.nix` com revisão fixa e `start-services` iniciando
     `hyprmusica daemon`.
   - Widgets da barra em `config.corn` e estilo em `style.css`.
   - `layer_rule` do namespace `hyprmusica` em `appearance.lua`.
   - README do Hyprland atualizado.
4. **Equalizador A**
   - Três `box` com `@keyframes` na margem superior, dentro de uma caixa de
     altura fixa.
   - Ao pausar, a animação congela e as barras somem por fade, sem mudar a
     largura do módulo.
5. **Documentação**
   - README reescrito: instalação com Nix e sem Nix, CLI, Ironbar e Waybar.
   - `docs/music-panel.md` atualizado para a CLI e os adaptadores.
   - `scripts/install.sh` para sistemas sem Nix e `examples/ironbar.css`.
6. **Opcional: equalizador que reage ao som**
   - Verificar se o `cava` captura o áudio em modo passivo no PipeWire.
   - Se sim, implementar `hyprmusica eq`, que imprime glifos para um `label`
     do Ironbar em modo `watch`. Se não, portar o `spectrum.js` com 3 bandas.
7. **Máquina Arch com Waybar**
   Hoje a máquina Arch roda a cópia antiga em
   `~/.config/quickshell/leogouveia` (branch `main` do `dotfiles`). Essa cópia
   junta o painel de áudio e o de música num só processo, e a Waybar chama
   `launch.sh` e `scripts/music-waybar.py` de lá. Passos:

   1. **Instalar o pacote.** Clonar o projeto em
      `~/Projects/hyprland/hyprmusica` e rodar
      `scripts/install.sh` numa revisão fixa. Isso instala em `~/.local`; o
      Quickshell e o `jq` vêm do pacman. O Arch tem `/usr/share/icons/Adwaita`,
      então os ícones funcionam sem ajuste.
   2. **Tirar a música da configuração antiga.** Em
      `~/.config/quickshell/leogouveia`, remover `panels/music/`,
      `scripts/music-waybar.py` e o `MusicPanel {}` do `shell.qml`.
      Remover também o ramo `music` do `launch.sh`. O painel de áudio continua
      ali. Sem isso, os dois processos publicariam a pill.
   3. **Atualizar a Waybar.** Em `~/.config/hypr/waybar/config.jsonc`,
      trocar o `custom/music`:
      - `exec`: `python3 ~/.local/share/hyprmusica/scripts/music-waybar.py`;
      - `on-click`: `hyprmusica toggle`;
      - `on-click-middle`: `hyprmusica action play-pause`;
      - `on-click-right`: `hyprmusica action next`.
      Os nomes de socket mudaram de `quickshell-music-*` para `hyprmusica-*`,
      então cliente e daemon precisam ser da mesma versão.
   4. **Ajustar o Hyprland.** A regra `quickshell-panel-animation` usa o
      namespace antigo `hypr-quickshell-music`. Trocar por `hyprmusica`,
      mantendo o namespace do painel de áudio.
   5. **Iniciar com a sessão.** Hoje o processo sobe sob demanda pelo
      `launch.sh ensure`. O cliente da Waybar já chama `hyprmusica ensure`
      quando não encontra o socket, então isso continua funcionando. Uma
      unidade systemd de usuário com `hyprmusica daemon` é opcional.
   6. **Validar.** Rodar `python3 tests/test_music_live.py` no clone, com uma
      instância do repositório e o daemon parado. Conferir a pill, o clique,
      o cartão abaixo da pill e o fechamento com Esc.
   7. **Registrar no `dotfiles`.** Commit no branch `main` com a remoção da
      música da configuração antiga e a nova Waybar. O código do widget não
      entra no `dotfiles`.

   Fica para depois: mover o painel de áudio para um projeto próprio, no
   mesmo padrão.

## Critérios de aceitação

- A barra mostra `Artista - Música` e acompanha a troca de faixa sem atraso
  perceptível.
- Os gestos do mouse na barra e os controles do cartão agem sobre o mesmo
  player.
- Com dois players abertos, a seleção segue `selection.js`. A escolha manual
  no cartão também vale para a barra.
- O módulo some quando nenhum player está aberto.
- O cartão abre abaixo do item clicado, fecha com Esc, clique fora ou ×, e
  mantém a animação.
- Com escala 1,5, o texto, os ícones e a capa aparecem nítidos.
- Fechar o Spotify não deixa erro nem estado antigo na barra.
- Sem música, o daemon fica ocioso, sem polling de metadados.
- O `~/.config/hypr` não contém código do widget, apenas configuração e a
  revisão fixada no `runtime.nix`.

## Decisões

- **Tomadas:** o nome é `hyprmusica` e o repositório é público.
- **Pendente: licença.** Sem ela, o código é visível mas não pode ser
  reutilizado.
- **Pendente: fonte do cartão.** O cartão usa CaskaydiaCove e a barra usa a
  Hack Nerd Font.
- **Pendente: equalizador que reage ao som** (etapa 6).

## Fora deste projeto

O HyprGuia ainda é copiado para `~/.config/hypr/hyprguia-src`. A próxima etapa
dele é seguir o padrão deste projeto:
- virar repositório em `~/Projects/hyprland/hyprguia`, com `package.nix`;
- o `runtime.nix` passa a buscá-lo por `fetchGit` numa revisão fixa;
- a cópia em `hyprguia-src` é removida.
