pragma Singleton
import QtQuick

QtObject {
    readonly property color foreground: "#f1e8ff"
    readonly property color secondary: "#aebed1"
    readonly property color accent: "#c8a2ec"
    // Fonte do cartão. A barra define a própria fonte no CSS dela.
    readonly property string textFont: "CaskaydiaCove Nerd Font Propo"
    // Raiz dos ícones simbólicos do Adwaita. O package.nix troca este caminho
    // pelo adwaita-icon-theme do Nixpkgs; fora do Nix vale o caminho do sistema.
    readonly property string adwaitaRoot: "file:///usr/share/icons/Adwaita"
}
