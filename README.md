# HyprMúsica

Widget de música para o Hyprland, feito em [Quickshell](https://quickshell.org).
Mostra na barra o que está tocando e abre um cartão com capa e controles para
qualquer player [MPRIS](https://specifications.freedesktop.org/mpris-spec/latest/):
Spotify, navegadores, mpv e outros.

- **Barra:** `Artista - Música` e um equalizador decorativo. Funciona com
  [Ironbar](https://github.com/JakeStanger/ironbar) e
  [Waybar](https://github.com/Alexays/Waybar).
- **Cartão:**
  - capa e fundo desfocado a partir dela;
  - seletor de player;
  - anterior, reproduzir/pausar e próxima;
  - progresso com seek;
  - volume, aleatório e repetição.
- **Um player para tudo:** um único processo mantém o modelo MPRIS, então a
  barra e o cartão sempre controlam o mesmo player.
- **Seleção automática:** player escolhido à mão; senão, app dedicado tocando;
  senão, navegador tocando; senão, o último player disponível.
- **Sem polling:** a barra só é atualizada quando a faixa ou o estado mudam.

Para entender o código, leia o [guia de implementação](docs/music-panel.md).
O plano e o andamento estão em [PLAN.md](PLAN.md).

## Requisitos

- Hyprland, com `hyprctl` no PATH.
- Quickshell 0.3.2.
- `jq`.
- Fonte CaskaydiaCove Nerd Font Propo para o cartão. Troque em `theme/Theme.qml`.
- Ícones Adwaita. O pacote Nix já os inclui.
- Ironbar ou Waybar. Para a Waybar, também `python3`.

## Instalação

### NixOS ou Nix

O projeto expõe um `package.nix` no formato do `callPackage` e um `flake.nix`.
Para incluí-lo nas ferramentas da sessão com uma revisão fixa:

```nix
hyprmusicaSrc = builtins.fetchGit {
  url = "https://github.com/leogouveia/hyprmusica.git";
  rev = "<commit>";
};
hyprmusica = pkgs.callPackage "${hyprmusicaSrc}/package.nix" { };
```

O pacote roda os testes de seleção no build. A CLI aponta para o Quickshell e o
`jq` do Nixpkgs, e os ícones vêm do `adwaita-icon-theme`.

Construir só o pacote: `nix build`.

### Sem Nix (Arch, CachyOS…)

```bash
git clone https://github.com/leogouveia/hyprmusica.git
cd hyprmusica
git checkout <tag ou commit>
scripts/install.sh              # instala em ~/.local
```

O script verifica as dependências, roda os testes de seleção e instala em
`~/.local/share/hyprmusica` e `~/.local/bin/hyprmusica`. A troca da versão
instalada acontece de uma vez. Passe outro prefixo como argumento, ou use
`scripts/install.sh --uninstall` para remover. A revisão instalada fica em
`~/.local/share/hyprmusica/VERSION`.

Depois de atualizar, reinicie o daemon.

### Iniciar com a sessão

Rode `hyprmusica daemon` no login, por exemplo numa unidade systemd de usuário
ligada à sessão do Hyprland. O daemon fica em primeiro plano. Sem daemon, o
primeiro comando que precisar dele (`toggle`, `open` ou `action`) inicia um
processo em segundo plano.

No Hyprland, aplique blur ao cartão e desative a animação do compositor nele,
porque o cartão tem animação própria:

```lua
hl.layer_rule({
  name = "hyprmusica",
  match = { namespace = "^hyprmusica$" },
  blur = true,
  ignore_alpha = 0.1,
  no_anim = true,
})
```

## CLI

| Comando | Efeito |
| --- | --- |
| `hyprmusica daemon` | Processo em primeiro plano, para o systemd. |
| `hyprmusica ensure` | Inicia em segundo plano se ainda não houver processo. |
| `hyprmusica toggle` / `open` | Abre o cartão abaixo do ponto do clique, no monitor do cursor. |
| `hyprmusica close` | Fecha o cartão. |
| `hyprmusica action NOME [VALOR]` | `play-pause`, `next`, `previous`, `seek` (segundos), `volume` (0–1), `shuffle`, `repeat`. |
| `hyprmusica select ID` | Escolhe o player pelo nome D-Bus. `""` volta para Automático. |
| `hyprmusica status` | Estado em JSON. |
| `hyprmusica stop` | Encerra o processo. |

O cartão abre logo abaixo da barra. A CLI encontra a barra pelo namespace da
layer, `^(ironbar|waybar)` por padrão. Para outra barra, defina
`HYPRMUSICA_BAR_NAMESPACE`.

## Ironbar

O daemon publica estas Ironvars e alterna as classes `playing`, `paused` e
`stopped` no módulo de nome `hyprmusica`:

| Ironvar | Conteúdo |
| --- | --- |
| `music_label` | `Artista - Música`, com markup escapado |
| `music_tooltip` | Faixa, artista, álbum e player |
| `music_state` | `playing`, `paused` ou `stopped` |
| `music_visible` | `true` quando há player |

Módulo de exemplo, em Corn:

```corn
$music = {
  type = "custom"
  name = "hyprmusica"
  class = "hyprmusica"
  show_if = "#music_visible"
  tooltip = "#music_tooltip"
  on_click_left = "hyprmusica toggle"
  on_click_middle = "hyprmusica action play-pause"
  on_scroll_up = "hyprmusica action previous"
  on_scroll_down = "hyprmusica action next"
  bar = [
    {
      type = "box"
      class = "equalizer"
      widgets = [
        { type = "box" class = "eq-bar eq-bar-1" }
        { type = "box" class = "eq-bar eq-bar-2" }
        { type = "box" class = "eq-bar eq-bar-3" }
      ]
    }
    { type = "label" class = "track" label = "#music_label" }
  ]
}
```

O equalizador é só CSS. Cada barra preenche uma caixa de altura fixa, e a
animação muda a margem superior. Sem música tocando, as barras somem por fade.
O CSS completo, com variáveis de altura, posição e duração do fade, está em
[`examples/ironbar.css`](examples/ironbar.css).

Depois de mudar o CSS, reinicie o Ironbar. No Ironbar 0.19.1, o
`ironbar reload` não aplicou as mudanças de estilo nos testes deste projeto.

## Waybar

O `WaybarAdapter` publica a pill por um socket local, e
`scripts/music-waybar.py` repassa o JSON para a Waybar:

```jsonc
"custom/music": {
  "exec": "python3 ~/.local/share/hyprmusica/scripts/music-waybar.py",
  "return-type": "json",
  "on-click": "hyprmusica toggle",
  "on-click-middle": "hyprmusica action play-pause",
  "on-click-right": "hyprmusica action next"
}
```

O JSON tem `text`, `tooltip`, `class` e `alt`. `class` e `alt` valem
`playing`, `paused` ou `stopped`. O cliente reconecta se o daemon reiniciar e
termina quando a Waybar fecha o pipe.

## Desenvolvimento

```bash
nix develop                 # quickshell, jq, node e python com PyGObject
quickshell --no-duplicate --daemonize --path .
bin/hyprmusica status       # sem Nix, a CLI usa o próprio repositório
```

Pare o daemon da sessão antes, para as duas instâncias não disputarem a barra.
Sem Nix, instale as mesmas ferramentas pelo gerenciador de pacotes.

Uma instância rodando do repositório recarrega o QML ao salvar. Os ícones do
cartão procuram `/usr/share/icons/Adwaita`; no NixOS eles só aparecem pelo
pacote.

### Testes

```bash
node panels/music/test_selection.cjs   # regra de seleção, sem players reais
python3 tests/test_music_live.py       # requer a instância do repositório rodando
```

O teste ao vivo cria um player MPRIS descartável e controla só ele. Ele
verifica seleção, comandos, metadados, a pill da Waybar e, com o Ironbar ativo,
as Ironvars. Ao terminar, restaura a escolha de player anterior.

## Estrutura

| Caminho | Conteúdo |
| --- | --- |
| `shell.qml` | Ponto de entrada. |
| `panels/music/` | Cartão, serviço MPRIS, regra de seleção e botões. |
| `panels/music/adapters/` | Publicação para o Ironbar e para a Waybar. |
| `components/`, `theme/` | Slider, botão genérico, cores, fonte e ícones. |
| `bin/hyprmusica` | CLI. |
| `scripts/` | Cliente da Waybar e instalação sem Nix. |
| `examples/` | CSS de exemplo para o Ironbar. |
| `tests/` | Teste ao vivo com MPRIS simulado. |
| `docs/` | Guia de implementação. |

## Licença

Ainda não definida.
