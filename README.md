# Quickshell pessoal — painéis de áudio e música

**Para entender o código da música:** leia [o guia de implementação](docs/music-panel.md).
Ele percorre os arquivos, os bindings, MPRIS, IPC, animação e integração com a Waybar.
Os arquivos de código também têm comentários por bloco.

Painéis de áudio e música acionados pelas respectivas pills da Waybar. O pacote instalado
do Quickshell permanece intacto; o `shell.qml` reúne os componentes de cada painel.
Não há início automático global, alteração de tema GTK/Qt ou configuração do GNOME.

## Uso

- Clique no som da Waybar para abrir ou fechar; Esc, clique fora e × fecham.
- O cabeçalho acompanha a saída padrão; o slider e o botão de mudo atuam nela.
- Entrada fluida de 280 ms: cartão emerge da direção da pill, desce e expande
  com deformação suave entre largura/altura e cantos que se acomodam.
  Saída inversa em 180 ms, recolhendo para a pill antes de ocultar a superfície.
  Alternar durante a animação inverte a partir do ponto atual, sem salto.
  Teclado e cliques são liberados no início do fechamento. Uma regra exclusiva
  no Hyprland desativa o fade do compositor só neste painel.
- Escolher uma saída define o padrão e transfere os fluxos em reprodução.
- A lista acompanha conexão, desconexão e volumes diretamente pelo PipeWire.
- Rodinha, clique do meio e clique direito da Waybar mantêm seus comandos atuais.
- O Quickshell inicia sob demanda uma única vez por configuração/conexão Wayland.

Comandos manuais (usar `sh`, não depende do bit executável):

```sh
sh ~/.config/quickshell/leogouveia/launch.sh open
sh ~/.config/quickshell/leogouveia/launch.sh close
sh ~/.config/quickshell/leogouveia/launch.sh stop
quickshell ipc -p ~/.config/quickshell/leogouveia call audio status
```

O lançador aceita somente sessão Hyprland e escolhe o monitor do clique. O painel
abre abaixo da Waybar, centralizado horizontalmente no ponto clicado da pill de
som, com ajuste nas bordas para permanecer dentro da tela. `scripts/anchor.py` calcula
coordenadas lógicas e respeita escala e rotação do monitor. A superfície
é overlay, sem reservar espaço no layout. Não são criados serviços habilitados
para todas as sessões. O início normal no GNOME não chama esse lançador.

## Recuperação após reinstalar

1. Restaurar os dotfiles com yadm, incluindo esta pasta, `~/.config/hypr/waybar/`
   e `~/.config/hypr/scripts/audio-panel/`.
2. Restaurar os pacotes do inventário Arch/CachyOS. Requisitos desta etapa:
   `quickshell`, `python`, `pipewire-pulse`, `wireplumber`, `jq`, `pavucontrol`
   e `ttf-cascadia-code-nerd`, além de Hyprland e Waybar já usados pela sessão.
3. Entrar no Hyprland e clicar no áudio da Waybar. Não é necessário habilitar serviço.

Base validada: Quickshell 0.3.2, Hyprland 0.57.1. O número completo do pacote
depende do repositório; a instalação atual é `quickshell 0.3.2-1.1` do CachyOS.
Os arquivos QML exigem compatibilidade de API; atualizações futuras podem pedir
ajustes. Estado, logs e caches gerados pelo Quickshell não pertencem ao yadm.

`panels/audio/scripts/select-output.py` reutiliza a rotina já testada de
`hypr/scripts/audio-panel/audio-panel.py`; manter ambos no backup. Ela usa nomes
estáveis dos dispositivos, preserva seus volumes e mudo e não troca microfone.
Se uma transferência falhar parcialmente, a mensagem fica visível no painel.
Nenhuma autenticação de Bluetooth ou troca automática de perfil está incluída.

## Reversão

No `custom/audio` da Waybar, trocar apenas `on-click` por:

```text
python3 /home/leogouveia/.config/hypr/scripts/audio-panel/audio-panel.py menu
```

Depois, recarregar a Waybar e executar o comando `stop` acima.
O painel GTK anterior e os demais módulos continuam disponíveis.

## Validação realizada

- Carregamento real da configuração, consulta IPC e conferência visual.
- Abrir/fechar pelo lançador e fechamento com Esc.
- Inserção/remoção de saída virtual e atualização de volume para 23%, sem trocar
  a saída padrão ou mudar os volumes dos dispositivos reais.
- Sete testes da rotina de áudio existente, incluindo transferência de fluxos.
- Bluetooth físico e vários monitores ainda dependem de teste no uso.

## Organização dos arquivos

- `shell.qml`: ponto de entrada, instancia os painéis.
- `panels/audio/AudioPanel.qml`: interface, animações, foco e IPC `audio`.
- `panels/audio/AudioService.qml`: estado PipeWire, nomes, volume, mudo e seleção de saída.
- `panels/audio/scripts/select-output.py`: adaptação da transferência de fluxos já testada.
- `theme/Theme.qml`: cores compartilhadas; `qmldir` registra o singleton.
- `scripts/anchor.py`: posicionamento no monitor do clique da Waybar.
- `launch.sh`: mantém a interface de comandos e inicia a instância sob demanda.

O painel de música fica em `panels/music/`. Botões e sliders reutilizáveis ficam
em `components/`. A implementação GTK de música foi preservada como alternativa,
mas não é iniciada pela Waybar atual.

## Música

- `panels/music/MusicPanel.qml`: capa, título, artista, álbum, controles, sliders,
  seletor de tocador, rolagem e janela sobre o desktop.
- `panels/music/MusicService.qml`: MPRIS nativo, capacidades, comandos, seleção e
  publicação do estado da pill por socket local na pasta privada da sessão.
- `panels/music/selection.js`: seleção automática pura, separada para teste.
- `components/PanelButton.qml` e `PanelSlider.qml`: controles com as cores do tema.
- `scripts/music-waybar.py`: transporte dos eventos JSON para a Waybar. Não possui
  modelo MPRIS, histórico, conta ou consulta periódica de tocadores. Reconecta se
  o Quickshell reiniciar e termina quando a Waybar fecha o pipe.

A escolha manual vale enquanto a instância da configuração estiver ativa. Se o
player sair, volta a Automático. No modo automático, aplicativos dedicados em
reprodução têm prioridade sobre navegadores; pausar mantém o último tocador.
O mesmo tocador alimenta o painel, a pill e seus cliques do meio/direito.
Recursos indisponíveis ficam desabilitados. Nenhum comando é enviado ao abrir,
fechar ou simplesmente escolher o tocador. O progresso só atualiza com o painel
aberto; seek com mouse é enviado ao soltar, preservando a seleção da faixa.

Uso:

```sh
sh ~/.config/quickshell/leogouveia/launch.sh music toggle
sh ~/.config/quickshell/leogouveia/launch.sh music open
sh ~/.config/quickshell/leogouveia/launch.sh music close
quickshell ipc -p ~/.config/quickshell/leogouveia call music status
quickshell log -p ~/.config/quickshell/leogouveia --tail 30 --follow
```

O clique esquerdo da pill abre/fecha, o meio pausa/retoma e o direito avança.
Esc, × e clique fora fecham. O seletor oferece Automático e os players detectados.
O painel abre no monitor do clique, com ajuste nas bordas e altura limitada à tela.
A configuração continua usando uma única instância Quickshell para áudio e música.

Validação:

```sh
node ~/.config/quickshell/leogouveia/panels/music/test_selection.cjs
python3 ~/.config/quickshell/leogouveia/tests/test_music_live.py
```

O segundo teste cria um MPRIS descartável e executa os controles somente nele.
Verifica seleção, pausa/retomada, anterior/próxima, seek, volume, aleatório,
repetição, metadados, eventos da pill, fim do pipe e saída do player. Ao terminar,
restaura a escolha anterior. Requer PyGObject já instalado, sem pacotes extras.
Conferência visual feita na sessão; Esc e integração da Waybar verificados.

Backup completo anterior à conclusão:
`~/.config/hypr/backups/20261112-180158-quickshell-music-complete/`.
Para reverter a integração, restaurar `waybar-config.jsonc` desse backup como
`~/.config/hypr/waybar/config.jsonc` e recarregar a Waybar (SIGUSR2). Isso volta a
iniciar o backend e o popup GTK antigos. Os arquivos antigos não foram removidos.

## Visual do painel de música

A composição segue a versão GTK original: cartão de 462×370, cantos de 22 px,
seletor discreto no topo, capa de 96×96 à esquerda dos metadados, botão circular
claro de reprodução e rodapé com aleatório, repetição, estado e volume compacto.
O fundo deriva da capa, com blur forte via QtQuick.Effects.MultiEffect, opacidade
50%, véu escuro e máscara arredondada. Não há processamento de imagem em Python.
Tipografia: CaskaydiaCove Nerd Font Propo, a mesma do CSS GTK anterior.
`panels/music/MusicIconButton.qml` usa diretamente os SVG simbólicos de Adwaita,
fornecidos por `adwaita-icon-theme` já instalado, e independe do tema Qt ativo.
Sliders usam a cor azul-clara e a alça pequena da versão anterior.
O monitor do clique é respeitado; o cartão fica centralizado nesse monitor como
no GTK. Há rolagem quando a altura disponível é menor que a do cartão.
Backup anterior ao ajuste visual: `~/.config/hypr/backups/20261112-182344-music-gtk-appearance/`.

## Animação da música

A música usa a mesma entrada fluida do áudio: 280 ms de expansão a partir da
pill, deformação suave entre largura/altura e cantos que se acomodam. A saída
inversa dura 180 ms. Interromper a transição parte do progresso atual.
O cartão permanece em 462×370; a superfície tem espaço transparente adicional
para desenhar a animação. A regra `quickshell-panel-animation` desativa o fade
nativo do compositor somente nos namespaces dos painéis de áudio e música.
Ao iniciar o fechamento, o teclado e a região de clique são liberados; a
superfície só desaparece quando a animação termina. O fundo desfocado participa
da saída, sem sumir antes do cartão. A consulta IPC `music status` inclui
`reveal` e `animating` para diagnóstico. Entrada/saída/reversão validadas ao vivo.
