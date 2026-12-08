import QtQuick
import QtQuick.Controls.Basic
import "../theme"

// Botão genérico de texto para futuros painéis. O visual compacto da música
// usa MusicIconButton.qml; este componente foi preservado como alternativa.
Button {
    id: control

    // emphasized destaca uma ação. Não representa seleção nem executa comandos.
    property bool emphasized: false

    implicitHeight: 38
    implicitWidth: Math.max(38, implicitContentWidth + 24)
    opacity: enabled ? 1 : 0.38
    hoverEnabled: true

    background: Rectangle {
        radius: 10
        color: control.down ? "#52617a" : control.emphasized ? "#514262" : control.hovered ? "#354861" : "#243346"
        border.width: control.activeFocus ? 1 : 0
        border.color: Theme.accent
    }

    contentItem: Text {
        text: control.text
        color: Theme.foreground
        font.pixelSize: 13
        font.weight: control.emphasized ? Font.DemiBold : Font.Normal
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }

}
