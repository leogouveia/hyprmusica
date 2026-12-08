// ADAPTADOR DO IRONBAR: publica o estado da barra como Ironvars e alterna a
// classe CSS do módulo `hyprmusica`. Só roda quando o estado muda; sem polling.
//
// Ironvars publicadas:
//   music_label    "Artista - Música", com markup escapado
//   music_tooltip  faixa, artista, álbum e player, em texto puro
//   music_state    playing, paused ou stopped
//   music_visible  true quando há player
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

Scope {
    id: root
    required property var service
    // Uma publicação por vez. Mudanças durante a escrita disparam outra no fim,
    // sempre com o estado mais recente, para que a ordem nunca se inverta.
    property bool pending: false

    function publish(): void {
        if (writer.running) { pending = true; return; }
        const s = service.barState;
        writer.command = ["sh", "-c", script, "hyprmusica-ironbar",
            s.label, s.tooltip, s.state, s.visible ? "true" : "false"];
        writer.running = true;
    }

    // O `--` permite valores que começam com hífen. Sem o socket do Ironbar não
    // há nada a fazer. A classe falha em silêncio se o módulo não existir.
    readonly property string script: '
        [ -S "$XDG_RUNTIME_DIR/ironbar-ipc.sock" ] || exit 0
        ironbar var set music_label -- "$1" >/dev/null
        ironbar var set music_tooltip -- "$2" >/dev/null
        ironbar var set music_state -- "$3" >/dev/null
        ironbar var set music_visible -- "$4" >/dev/null
        for class in playing paused stopped; do
            if [ "$class" = "$3" ]; then verb=add-class; else verb=remove-class; fi
            ironbar style "$verb" hyprmusica "$class" >/dev/null 2>&1
        done
        exit 0'

    Process {
        id: writer
        onExited: if (root.pending) { root.pending = false; Qt.callLater(root.publish); }
    }

    Connections {
        target: root.service
        function onBarStateChanged(): void { root.publish(); }
    }
    Component.onCompleted: publish()

    // Ao reiniciar, o Ironbar começa sem as Ironvars. A barra abre uma layer
    // com namespace ironbar; republicamos depois que o IPC dela fica pronto.
    Connections {
        target: Hyprland
        function onRawEvent(event): void {
            if (event.name === "openlayer" && event.data.startsWith("ironbar")) restartDelay.restart();
        }
    }
    Timer { id: restartDelay; interval: 750; onTriggered: root.publish() }
}
