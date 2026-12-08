// INTERFACE: compõe o visual GTK e conversa com MusicService.
// Imports: QtQuick desenha/anima; Effects aplica blur/máscaras; Layouts organiza
// linhas; Controls fornece ComboBox/Popup; Io expõe IPC; Wayland cria a layer;
// Hyprland fornece o fechamento por clique fora. Leia docs/music-panel.md.
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import QtQuick.Controls.Basic
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "../../components"
import "../../theme"

Scope {
    id: root
    readonly property string textFont: Theme.textFont
    // opened é a intenção (aberto/fechado); reveal é o progresso visual 0..1.
    // Eles são distintos para deixar a saída terminar depois de opened virar false.
    property real reveal: 0
    property bool opened: false
    // Pequeno atraso antes do grab evita reagir à liberação de um foco anterior.
    property bool focusReady: false
    // Coordenadas lógicas do clique, calculadas pela CLI bin/hyprmusica.
    // O cartão fica abaixo do ponto do clique; anchorX também orienta a origem
    // da animação.
    property string screenName: ""
    property int anchorX: 0
    property int anchorY: 50
    // Uma instância do serviço para esta interface e para as barras. Nenhuma consulta
    // ao backend Python GTK antigo é feita aqui.
    MusicService { id: music }

    // Atualiza o destino antes de abrir; o mesmo método serve para openAt/toggleAt.
    function showOn(monitor: string, x: int, y: int): void {
        screenName = monitor;
        anchorX = x;
        anchorY = y;
        opened = true;
    }
    // As propriedades position/length do Quickshell já são segundos.
    // floor remove frações; % pega o resto; padStart produz, por exemplo, 3:05.
    function formatTime(seconds: real): string {
        const total = Math.max(0, Math.floor(seconds));
        return Math.floor(total / 60) + ":" + String(total % 60).padStart(2, "0");
    }
    // Para/reinicia a animação DO valor atual. A duração proporcional à distância
    // restante evita um salto ou uma volta à origem se o clique inverter a direção.
    onOpenedChanged: {
        focusReady = false;
        focusArm.stop();
        if (opened) { focusArm.start(); card.forceActiveFocus(); }
        motion.stop();
        motion.to = opened ? 1 : 0;
        motion.duration = Math.round((opened ? 280 : 180) * Math.abs(motion.to - reveal));
        // A curva altera a velocidade, não o estado: entrada desacelera no final;
        // saída acelera/desacelera para recolher o cartão suavemente.
        motion.easing.type = opened ? Easing.OutCubic : Easing.InOutCubic;
        motion.start();
    }
    // Modifica somente reveal. Dimensões, opacidade e deslocamento leem esse valor.
    NumberAnimation { id: motion; target: root; property: "reveal" }
    Timer { id: focusArm; interval: 45; onTriggered: if (root.opened) root.focusReady = true }
    // position não notifica cada avanço por padrão. Emitir positionChanged faz
    // os bindings relerem a posição calculada pelo Quickshell a cada 500 ms.
    // Não roda com o painel fechado/pausado e não envia Seek ao player.
    Timer {
        interval: 500
        repeat: true
        triggeredOnStart: true
        running: root.opened && !!music.current && music.current.isPlaying && music.current.positionSupported
        onTriggered: music.current.positionChanged()
    }
    // Entrada externa: bin/hyprmusica e comandos quickshell ipc ... call music ...
    // open/close/toggle funcionam manualmente; as variantes At recebem coordenadas.
    // selectPlayer/action encaminham ao serviço; status só consulta, não controla.
    IpcHandler {
        target: "music"
        function toggle(): void { root.opened = !root.opened; }
        function open(): void { root.opened = true; }
        function close(): void { root.opened = false; }
        function openAt(monitor: string, x: int, y: int): void { root.showOn(monitor, x, y); }
        function toggleAt(monitor: string, x: int, y: int): void {
            if (root.opened) root.opened = false; else root.showOn(monitor, x, y);
        }
        function selectPlayer(id: string): void { music.selectPlayer(id); }
        function action(name: string, value: real): void { music.runAction(name, value); }
        function status(): string {
            const p = music.current;
            return JSON.stringify({open: root.opened, visible: panel.visible, reveal: root.reveal, animating: motion.running, manual: music.manualPlayerId,
                selected: p?.dbusName || "", title: p?.trackTitle || "", artist: p?.trackArtist || "",
                playing: p?.isPlaying ?? false, volume: p?.volume ?? 0,
                canTogglePlaying: p?.canTogglePlaying ?? false, canSeek: music.canSeek,
                players: music.playerOptions, pill: JSON.parse(music.pillJson)});
        }
    }
    // Superfície layer-shell sobre o desktop. Não é uma janela normal no layout.
    PanelWindow {
        id: panel
        // Mantém a superfície viva até a animação de saída alcançar zero.
        visible: root.opened || root.reveal > 0 || motion.running
        screen: Quickshell.screens.find(s => s.name === root.screenName) || Quickshell.screens[0]
        anchors { top: true; left: true }
        margins {
            top: root.anchorY - 12
            // Centralizado no ponto do clique, que fica dentro do item da barra.
            // Sem âncora (open/toggle sem coordenadas), centraliza no monitor.
            // Os limites mantêm 12 px de folga das bordas da tela.
            left: {
                const screenWidth = panel.screen?.width || 1920;
                const wanted = root.screenName ? root.anchorX - panel.width / 2 : (screenWidth - panel.width) / 2;
                return Math.round(Math.max(12, Math.min(screenWidth - panel.width - 12, wanted)));
            }
        }
        // Superfície 470 px = cartão de 462 + margens transparentes de 4 por lado.
        // A altura acrescenta 16 em cima + 4 embaixo para a animação. Em uma tela
        // menor, a janela é limitada e o Flickable permite rolar o conteúdo.
        implicitWidth: 470
        implicitHeight: Math.min(scroll.contentHeight + 20, Math.max(120, (screen?.height || 900) - root.anchorY))
        // Ignore não reserva espaço no layout; color transparent permite os cantos.
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.namespace: "hyprmusica"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.opened ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        // Libera teclado e cliques no início da animação de saída.
        mask: Region { width: root.opened ? panel.width : 0; height: root.opened ? panel.height : 0 }
        // Captura clique fora para fechar. Não confundir com o foco de teclado
        // acima: são mecanismos diferentes. O popup do seletor não deve fechá-lo.
        HyprlandFocusGrab {
            windows: [panel]
            active: root.opened && root.focusReady
            onCleared: if (root.focusReady && !selector.popup.visible) root.opened = false
        }
        Rectangle {
            id: card
            anchors.fill: parent
            anchors.margins: 4
            anchors.topMargin: 16
            // p limita reveal; ripple é uma oscilação pequena que some quando p=1.
            // Raio e Scale mudam só o desenho, preservando o layout interno.
            readonly property real p: Math.max(0, Math.min(1, root.reveal))
            readonly property real ripple: Math.sin(3 * Math.PI * p) * (1 - p) * 0.06
            radius: 22 + 54 * (1 - p)
            enabled: root.opened
            // Durante o movimento, compõe o cartão em uma camada antes de transformar.
            layer.enabled: motion.running
            // O fundo aparece antes do fim da expansão (opacidade completa em p=0.4).
            opacity: Math.min(1, p * 2.5)
            transform: [
                // A origem segue o ponto do clique. x/y escalam em ritmos diferentes, com
                // ripple em sentidos opostos para a deformação suave do áudio.
                Scale {
                    origin.x: root.screenName ? Math.max(18, Math.min(card.width - 18, root.anchorX - panel.margins.left - 4)) : card.width / 2
                    origin.y: 0
                    xScale: 0.14 + 0.86 * card.p + card.ripple
                    yScale: 0.03 + 0.97 * card.p - card.ripple * 0.5
                },
                Translate { y: -12 * (1 - card.p) }
            ]
            color: "#bf121a24"
            focus: true
            // Esc fecha primeiro a lista suspensa; um novo Esc fecha o painel.
            Keys.onEscapePressed: {
                if (selector.popup.visible) selector.popup.close(); else root.opened = false;
            }
            // Mesma composição do GTK: capa muito suavizada a 50% e véu escuro.
            // Fonte escondida: MultiEffect desenha a versão filtrada. A miniatura
            // de fundo é independente da capa nítida mostrada no cabeçalho.
            Image {
                id: backgroundArt
                anchors.fill: parent
                source: music.current?.trackArtUrl || ""
                sourceSize.width: 512
                sourceSize.height: 410
                asynchronous: true
                fillMode: Image.PreserveAspectCrop
                visible: false
            }
            // Branco = preservar; transparente = cortar. layer.enabled transforma
            // o retângulo arredondado em textura para a máscara do shader.
            Rectangle {
                id: backgroundMask
                anchors.fill: parent
                radius: card.radius
                color: "white"
                layer.enabled: true
                visible: false
            }
            // Blur forte + opacidade de 50%; sem padding automático para não
            // vazar da superfície. Continua visível durante a animação de saída.
            MultiEffect {
                anchors.fill: parent
                source: backgroundArt
                visible: panel.visible && backgroundArt.status === Image.Ready
                opacity: 0.50
                blurEnabled: true
                blurMax: 64
                blurMultiplier: 1.2
                blur: 1
                autoPaddingEnabled: false
                maskEnabled: true
                maskSource: backgroundMask
            }
            Rectangle { anchors.fill: parent; radius: card.radius; color: "#6b090d13" }
            Rectangle {
                anchors.fill: parent
                radius: card.radius
                color: "transparent"
                border.color: "#38c8dceb"
                border.width: 1
            }
            // Só o conteúdo visual recebe esta opacidade atrasada; o fundo já
            // começou a aparecer. clip corta o conteúdo ao rolar em telas menores.
            Flickable {
                id: scroll
                opacity: Math.max(0, Math.min(1, (card.p - 0.18) / 0.65))
                anchors.fill: parent
                contentHeight: music.errorMessage === "" ? 370 : 406
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar {}
                Item {
                    width: scroll.width
                    height: scroll.contentHeight
                    // TOPO — seletor e fechar. As posições compactas reproduzem
                    // o cartão GTK de 462×370; não são dimensões do monitor.
                    RowLayout {
                        x: 20; y: 16
                        width: parent.width - 40
                        height: 32
                        spacing: 8
                        ComboBox {
                            id: selector
                            Layout.fillWidth: true
                            implicitHeight: 30
                            model: music.playerOptions
                            textRole: "label"
                            // Índice acompanha o id manual. O índice 0 é Automático.
                            currentIndex: Math.max(0, music.playerOptions.findIndex(p => p.playerId === music.manualPlayerId))
                            displayText: currentIndex === 0 ? "Automático" + (music.current?.identity ? " · " + music.current.identity : "") : currentText
                            // activated é uma escolha do usuário. Não usamos
                            // currentIndexChanged, que também ocorre em atualizações do modelo.
                            onActivated: index => music.selectPlayer(music.playerOptions[index].playerId)
                            leftPadding: 8; rightPadding: 28
                            background: Rectangle { radius: 8; color: selector.hovered ? "#1fffffff" : "transparent"; border.width: selector.activeFocus ? 1 : 0; border.color: "#38c8dceb" }
                            contentItem: Text {
                                text: selector.displayText
                                color: "#c4d4e0"
                                font.family: root.textFont
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                verticalAlignment: Text.AlignVCenter
                                elide: Text.ElideRight
                            }
                            indicator: Text { x: selector.width - 20; anchors.verticalCenter: parent.verticalCenter; text: "▾"; color: "#c4d4e0"; font.pixelSize: 14 }
                            // Modelo de cada opção; popup é a lista suspensa.
                            // A lista só instancia itens enquanto estiver aberta.
                            delegate: ItemDelegate {
                                required property var modelData
                                required property int index
                                width: selector.width
                                height: 34
                                highlighted: selector.highlightedIndex === index
                                background: Rectangle { radius: 6; color: parent.highlighted ? "#354554" : "transparent" }
                                contentItem: Text { text: modelData.label; color: "#edf3f8"; font.family: root.textFont; font.pixelSize: 12; elide: Text.ElideRight; verticalAlignment: Text.AlignVCenter }
                            }
                            popup: Popup {
                                y: selector.height + 4
                                width: selector.width
                                padding: 4
                                implicitHeight: Math.min(contentItem.implicitHeight + 8, 210)
                                background: Rectangle { radius: 10; color: "#202c37"; border.width: 1; border.color: "#52616e" }
                                contentItem: ListView {
                                    clip: true
                                    implicitHeight: contentHeight
                                    model: selector.popup.visible ? selector.delegateModel : null
                                    currentIndex: selector.highlightedIndex
                                    ScrollIndicator.vertical: ScrollIndicator {}
                                }
                            }
                        }
                        MusicIconButton { iconName: "window-close-symbolic"; iconSize: 14; hint: "Fechar · Esc"; implicitWidth: 30; implicitHeight: 30; onClicked: root.opened = false }
                    }
                    // CABEÇALHO — capa de 96 px + título, artista e álbum.
                    RowLayout {
                        x: 20; y: 66
                        width: parent.width - 40
                        height: 96
                        spacing: 18
                        Rectangle {
                            Layout.preferredWidth: 96
                            Layout.preferredHeight: 96
                            radius: 14
                            color: "#eb121a24"
                            Image {
                                id: artwork
                                anchors.fill: parent
                                source: music.current?.trackArtUrl || ""
                                asynchronous: true
                                sourceSize.width: 192
                                sourceSize.height: 192
                                fillMode: Image.PreserveAspectCrop
                                layer.enabled: true
                                // Recorte da capa em cantos de 14 px, sem borrar a imagem.
                                layer.effect: MultiEffect { maskEnabled: true; maskSource: coverMask }
                            }
                            Rectangle { id: coverMask; anchors.fill: parent; radius: 14; color: "white"; visible: false; layer.enabled: true }
                            Text { anchors.centerIn: parent; visible: artwork.status !== Image.Ready; text: "♪"; color: "#b3a6c7e0"; font.pixelSize: 34 }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            spacing: 5
                            Text {
                                Layout.fillWidth: true
                                text: music.current?.trackTitle || "Nenhuma mídia em reprodução"
                                font.family: root.textFont
                                font.pixelSize: 18
                                font.weight: Font.Bold
                                color: "white"
                                wrapMode: Text.Wrap
                                maximumLineCount: 2
                                elide: Text.ElideRight
                            }
                            Text { Layout.fillWidth: true; text: music.current?.trackArtist || music.current?.identity || "Abra um tocador de música"; font.family: root.textFont; font.pixelSize: 13; color: "#d0dce5"; elide: Text.ElideRight }
                            Text { Layout.fillWidth: true; text: music.current?.trackAlbum || ""; font.family: root.textFont; font.pixelSize: 11; color: "#9eafbe"; elide: Text.ElideRight }
                        }
                    }
                    // REPRODUÇÃO — os botões só chamam o serviço. enabled lê
                    // capacidades do player, por isso controles podem ficar apagados.
                    RowLayout {
                        y: 180
                        height: 48
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 20
                        MusicIconButton { iconName: "media-skip-backward-symbolic"; hint: "Faixa anterior"; enabled: music.current?.canGoPrevious ?? false; onClicked: music.previous() }
                        MusicIconButton { iconName: music.current?.isPlaying ? "media-playback-pause-symbolic" : "media-playback-start-symbolic"; primary: true; hint: music.current?.isPlaying ? "Pausar" : "Reproduzir"; enabled: music.current?.canTogglePlaying ?? false; onClicked: music.togglePlaying() }
                        MusicIconButton { iconName: "media-skip-forward-symbolic"; hint: "Próxima faixa"; enabled: music.current?.canGoNext ?? false; onClicked: music.next() }
                    }
                    // PROGRESSO — bind automático durante reprodução; arrasto
                    // suspende o binding para o timer não puxar a alça de volta.
                    PanelSlider {
                        id: progress
                        x: 20; y: 234
                        width: parent.width - 40
                        from: 0
                        to: Math.max(1, music.current?.length || 0)
                        enabled: music.canSeek
                        // Guardamos player/faixa no começo do arrasto: se mudarem
                        // antes de soltar, não aplicamos o seek à faixa errada.
                        property string dragPlayerId: ""
                        property int dragTrack: -1
                        property real dragValue: 0
                        // RestoreNone mantém a posição arrastada enquanto o
                        // binding está desligado; dragValue guarda o valor a confirmar.
                        Binding { target: progress; property: "value"; value: music.current?.position || 0; when: !progress.pressed; restoreMode: Binding.RestoreNone }
                        onPressedChanged: {
                            if (pressed) { dragPlayerId = music.current?.dbusName || ""; dragTrack = music.current?.uniqueId ?? -1; dragValue = value; }
                            else if (dragPlayerId === music.current?.dbusName && dragTrack === music.current?.uniqueId) music.seekTo(dragValue);
                        }
                        // Com mouse, confirma ao soltar. Com teclado, pressed=false
                        // e onMoved confirma imediatamente. Atualização normal não dispara moved.
                        onMoved: { dragValue = value; if (!pressed) music.seekTo(value); }
                    }
                    RowLayout {
                        x: 20; y: 258
                        width: parent.width - 40
                        height: 14
                        Text { text: music.current?.positionSupported ? root.formatTime(progress.pressed ? progress.value : music.current.position) : "0:00"; font.family: root.textFont; font.pixelSize: 10; color: "#b0c2d0"; Layout.fillWidth: true }
                        Text { text: music.current?.lengthSupported ? root.formatTime(music.current.length) : "—"; font.family: root.textFont; font.pixelSize: 10; color: "#b0c2d0" }
                    }
                    // RODAPÉ — divisor, aleatório, repetição, estado e volume do player.
                    Rectangle { x: 20; y: 284; width: parent.width - 40; height: 1; color: "#21e1ebf5" }
                    RowLayout {
                        x: 20; y: 294
                        width: parent.width - 40
                        height: 40
                        spacing: 8
                        MusicIconButton { iconName: "media-playlist-shuffle-symbolic"; hint: music.current?.shuffle ? "Aleatório ligado" : "Aleatório desligado"; highlighted: music.current?.shuffle ?? false; enabled: !!music.current && music.current.canControl && music.current.shuffleSupported; onClicked: music.toggleShuffle() }
                        MusicIconButton { iconName: music.repeatLabel === "Faixa" ? "media-playlist-repeat-song-symbolic" : "media-playlist-repeat-symbolic"; hint: "Repetição: " + music.repeatLabel; highlighted: music.repeatLabel === "Faixa" || music.repeatLabel === "Lista"; enabled: !!music.current && music.current.canControl && music.current.loopSupported; onClicked: music.cycleRepeat() }
                        Text { text: music.current?.isPlaying ? "TOCANDO" : music.current ? "PAUSADO" : "SEM PLAYER"; Layout.fillWidth: true; color: "#9eafbe"; font.family: root.textFont; font.pixelSize: 9; font.weight: Font.DemiBold }
                        MusicIconButton { iconName: "audio-volume-medium-symbolic"; hint: "Volume deste tocador"; iconSize: 16; implicitWidth: 16; implicitHeight: 24; focusPolicy: Qt.NoFocus }
                        // Volume 0..1 do aplicativo (não PipeWire/sistema).
                        // O binding fica suspenso durante o arrasto para evitar disputa.
                        PanelSlider {
                            id: playerVolume
                            Layout.preferredWidth: 84
                            from: 0; to: 1; stepSize: 0.01
                            enabled: music.canVolume
                            ToolTip.visible: hovered
                            ToolTip.text: "Volume deste tocador · " + Math.round(value * 100) + "%"
                            Binding { target: playerVolume; property: "value"; value: music.current?.volume || 0; when: !playerVolume.pressed; restoreMode: Binding.RestoreNone }
                            onMoved: music.setVolume(value)
                        }
                    }
                    Text { x: 20; y: 350; width: parent.width - 40; visible: music.errorMessage !== ""; text: music.errorMessage; color: "#f4a6a6"; wrapMode: Text.Wrap; font.family: root.textFont; font.pixelSize: 11 }
                }
            }
        }
    }
}
