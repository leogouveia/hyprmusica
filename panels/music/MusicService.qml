// SERVIÇO: estado e comandos, sem elementos visuais.
// QtQml: Connections/Component; Models: Instantiator; Io: publicação para a Waybar.
// Leia docs/music-panel.md junto deste arquivo.
import QtQml
import QtQml.Models
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import "selection.js" as Selection

// Um único modelo MPRIS alimenta os controles e a pill da Waybar.
Scope {
    id: root
    // O Quickshell detecta os players por D-Bus. values expõe uma lista reativa:
    // este binding muda quando um player aparece ou desaparece, sem polling.
    readonly property var players: Mpris.players.values
    // current é o objeto MprisPlayer, não o nome do aplicativo.
    // null significa que ainda não há tocador disponível/selecionado.
    property var current: null
    // String vazia = Automático. dbusName distingue instâncias do mesmo app.
    // A escolha vive em memória; recarregar a configuração recria este estado.
    property string manualPlayerId: ""
    property string errorMessage: ""
    // Modelo do ComboBox: label é o texto; playerId é o valor da opção.
    // map transforma objetos MPRIS; ... insere suas opções depois de Automático.
    readonly property var playerOptions: [{label: "Automático", playerId: ""},
        ...players.map(p => ({label: p.identity || p.dbusName, playerId: p.dbusName}))]
    // Capacidades compostas usadas pela interface E antes de enviar comandos.
    // Seek exige posição e duração válidas; nem todo player implementa isso.
    readonly property bool canSeek: !!current && current.canSeek && current.positionSupported
        && current.lengthSupported && current.length > 0
    readonly property bool canVolume: !!current && current.canControl && current.volumeSupported
    // Estados legíveis para tooltips e destaque. São bindings: acompanham current.
    readonly property string repeatLabel: !current?.loopSupported ? "Indisponível"
        : current.loopState === MprisLoopState.Track ? "Faixa"
        : current.loopState === MprisLoopState.Playlist ? "Lista" : "Desligada"
    readonly property string stateName: current?.isPlaying ? "playing"
        : current?.playbackState === MprisPlaybackState.Paused ? "paused" : "stopped"
    // JSON consumido por custom/music da Waybar. Esta propriedade é reavaliada
    // ao mudar player, metadados ou reprodução; não acompanha o timer de posição.
    // Mantemos a abreviação só na pill; o tooltip recebe os metadados completos.
    readonly property string pillJson: {
        const title = current?.trackTitle || "Sem reprodução";
        const artist = current?.trackArtist || "";
        const label = title + (artist ? " — " + artist : "");
        const shortened = label.length > 36 ? label.slice(0, 35).replace(/\s+$/, "") + "…" : label;
        const icon = stateName === "playing" ? "▶" : stateName === "paused" ? "Ⅱ" : "♪";
        return JSON.stringify({text: escapeMarkup(icon + " " + shortened),
            tooltip: escapeMarkup([title, artist, current?.identity || "Nenhum tocador",
                "Clique: controles · Meio: pausar/retomar · Direito: próxima"].filter(Boolean).join("\n")),
            class: stateName, alt: stateName});
    }
    // JSON.stringify cuida da sintaxe JSON; isto cuida do markup Pango da Waybar.
    // Sem escapar, um título com < ou & poderia ser interpretado como marcação.
    function escapeMarkup(text: string): string {
        return text.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
    }
    // selection.js decide usando dados simples. Aqui traduzimos o id escolhido
    // de volta ao objeto MprisPlayer e descartamos uma preferência desconectada.
    function updateCurrent(): void {
        if (manualPlayerId && !players.some(p => p.dbusName === manualPlayerId)) manualPlayerId = "";
        const id = Selection.chooseId(players.map(p => ({id: p.dbusName, playing: p.isPlaying})),
            current?.dbusName || "", manualPlayerId);
        const next = players.find(p => p.dbusName === id) || null;
        if (next !== current) errorMessage = "";
        current = next;
    }
    // Entrada do seletor/IPC. Uma escolha inválida é ignorada; "" pede Automático.
    // Escolher um player não manda Play: apenas muda o alvo dos controles.
    function selectPlayer(id: string): void {
        if (id && !players.some(p => p.dbusName === id)) return;
        manualPlayerId = id;
        updateCurrent();
    }
    // Ponto único de execução, compartilhado por botões e cliques da Waybar.
    // value só interessa a seek (segundos) e volume (0..1). Clamps limitam os valores.
    // O catch trata exceções imediatas JS; erros D-Bus assíncronos também podem
    // aparecer no log nativo do Quickshell, sem passar por este catch.
    function runAction(action: string, value: real): void {
        if (!current) return;
        errorMessage = "";
        try {
            switch (action) {
            case "previous": if (current.canGoPrevious) current.previous(); break;
            case "next": if (current.canGoNext) current.next(); break;
            case "play-pause": if (current.canTogglePlaying) current.togglePlaying(); break;
            case "seek":
                if (canSeek && Number.isFinite(value)) current.position = Math.max(0, Math.min(current.length, value));
                break;
            case "volume":
                if (canVolume && Number.isFinite(value)) current.volume = Math.max(0, Math.min(1, value));
                break;
            case "shuffle":
                if (current.canControl && current.shuffleSupported) current.shuffle = !current.shuffle;
                break;
            case "repeat":
                if (current.canControl && current.loopSupported) {
                    current.loopState = current.loopState === MprisLoopState.None ? MprisLoopState.Playlist
                        : current.loopState === MprisLoopState.Playlist ? MprisLoopState.Track : MprisLoopState.None;
                }
                break;
            }
        } catch (error) {
            errorMessage = "O tocador não aceitou o comando: " + error;
            console.warn("[music]", errorMessage);
        }
    }
    // Fachada simples para o QML da interface: evita espalhar nomes de ações
    // e faz todos os caminhos respeitarem as mesmas verificações.
    function previous(): void { runAction("previous", 0); }
    function next(): void { runAction("next", 0); }
    function togglePlaying(): void { runAction("play-pause", 0); }
    function seekTo(seconds: real): void { runAction("seek", seconds); }
    function setVolume(value: real): void { runAction("volume", value); }
    function toggleShuffle(): void { runAction("shuffle", 0); }
    function cycleRepeat(): void { runAction("repeat", 0); }
    // Primeiro cálculo depois da criação + novos cálculos quando a lista muda.
    Component.onCompleted: updateCurrent()
    onPlayersChanged: updateCurrent()
    // A lista pode ser a mesma enquanto um player muda de Playing para Paused.
    // Criamos um Connections por player para ouvir esse segundo tipo de mudança.
    // Instantiator cria objetos sem interface; Repeater serviria para itens visuais.
    Instantiator {
        model: root.players
        delegate: Connections {
            required property var modelData
            target: modelData
            function onPlaybackStateChanged(): void { root.updateCurrent(); }
        }
    }
    // Cliente da Waybar recebe JSON por eventos; não possui outro modelo MPRIS.
    SocketServer {
        active: true
        // O caminho deve coincidir com scripts/music-waybar.py. O último trecho
        // da assinatura Hyprland separa sessões e mantém o nome do socket curto.
        // XDG_RUNTIME_DIR é o diretório privado do usuário; não usamos TCP/rede.
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/quickshell-music-"
            + Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE").split("_").pop() + ".sock"
        // Uma instância Socket é criada para cada assinante da pill.
        handler: Socket {
            id: client
            function publish(): void {
                if (connected) { write(root.pillJson + "\n"); flush(); }
            }
            // Novo assinante recebe o estado atual imediatamente, mesmo pausado.
            onConnectedChanged: if (connected) publish()
            // Socket não tem propriedade padrão para filhos anônimos: guardamos
            // Connections em uma propriedade. Depois só enviamos quando pillJson muda.
            // A quebra de linha delimita mensagens; flush libera a escrita pendente.
            property Connections listener: Connections {
                target: root
                function onPillJsonChanged(): void { client.publish(); }
            }
        }
    }
}
