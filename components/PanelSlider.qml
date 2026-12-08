import QtQuick
import QtQuick.Controls.Basic
import "../theme"

// SLIDER VISUAL: este componente só define trilho/alça/cores.
// from, to, value, enabled e a ação onMoved são definidos por quem o usa.
Slider {
    id: control

    implicitHeight: 20
    opacity: enabled ? 1 : 0.35

    // availableWidth/Height descontam o padding do controle. O trilho é
    // centralizado verticalmente; visualPosition já considera a direção visual.
    background: Rectangle {
        x: control.leftPadding
        y: control.topPadding + control.availableHeight / 2 - height / 2
        width: control.availableWidth
        height: 4
        radius: 3
        color: "#2ee1ebf5"

        // Preenchimento proporcional à posição da alça (0..1), não ao valor bruto.
        Rectangle {
            width: control.visualPosition * parent.width
            height: parent.height
            radius: 3
            color: "#c3dcea"
        }

    }

    // A alça percorre a largura útil menos seu próprio tamanho, para não
    // ultrapassar a ponta do trilho. O controle Slider continua tratando a entrada.
    handle: Rectangle {
        x: control.leftPadding + control.visualPosition * (control.availableWidth - width)
        y: control.topPadding + control.availableHeight / 2 - height / 2
        width: 9
        height: 9
        radius: 8
        color: control.activeFocus ? "#c3dcea" : "#edf3f8"
    }

}
