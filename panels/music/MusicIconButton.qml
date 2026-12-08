import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Effects
import Quickshell
import "../../theme"

// BOTÃO DA MÚSICA: altera o desenho do Button padrão, mantendo clique, foco
// e acessibilidade. A ação pertence a quem instancia (onClicked no painel).
Button {
    id: control

    // iconName escolhe o SVG; hint é tooltip e nome acessível.
    // primary cria o círculo claro de play; highlighted já existe em Button
    // e indica aleatório/repetição ativos (não redeclaramos a propriedade).
    property string iconName: ""
    property string hint: ""
    property bool primary: false
    property int iconSize: 16
    // Adwaita separa ícones em subpastas; usar caminho explícito mantém
    // os mesmos símbolos do GTK independentemente do tema Qt configurado.
    readonly property string iconFolder: iconName === "window-close-symbolic" ? "ui" : iconName.startsWith("media-playlist-") || iconName.startsWith("audio-volume-") ? "status" : "actions"

    implicitWidth: primary ? 48 : 40
    implicitHeight: primary ? 48 : 40
    hoverEnabled: true
    // A área clicável continua maior que o ícone; desabilitado fica atenuado.
    opacity: enabled ? 1 : 0.32
    Accessible.name: hint
    ToolTip.visible: hovered
    ToolTip.text: hint

    // primary/hover/activeFocus mudam só a aparência. Nenhum comando é enviado aqui.
    background: Rectangle {
        radius: width / 2
        color: control.primary ? (control.hovered ? "#c4dcee" : "#eaf2f7") : control.highlighted ? "#2e99bedc" : control.hovered || control.down ? "#1fffffff" : "transparent"
        border.width: control.activeFocus ? 1 : 0
        border.color: "#c3dcea"
    }

    // Imagem escondida vira fonte do MultiEffect. O efeito é quem a desenha
    // com contraste claro; o ícone do play permanece escuro sobre o círculo claro.
    contentItem: Item {
        Image {
            id: icon

            anchors.centerIn: parent
            width: control.iconSize
            height: control.iconSize
            sourceSize.width: control.iconSize
            sourceSize.height: control.iconSize
            // Os mesmos ícones simbólicos do GTK, sem depender do tema Qt ativo.
            source: Theme.adwaitaRoot + "/symbolic/" + control.iconFolder + "/" + control.iconName + ".svg"
            visible: false
        }

        MultiEffect {
            anchors.fill: icon
            source: icon
            brightness: control.primary ? 0 : 1
            colorization: 1
            colorizationColor: control.primary ? "#182331" : control.highlighted ? "#c3e3fa" : "#edf3f8"
        }

    }

}
