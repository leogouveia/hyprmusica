// ADAPTADOR DA WAYBAR: envia o JSON de `custom/music` por um socket local.
// scripts/music-waybar.py é o cliente que a Waybar executa. Sem cliente
// conectado, o servidor só espera.
import QtQml
import Quickshell
import Quickshell.Io

Scope {
    id: root
    required property var service

    SocketServer {
        active: true
        // O caminho deve coincidir com scripts/music-waybar.py. O último trecho
        // da assinatura do Hyprland separa sessões e mantém o nome curto.
        // XDG_RUNTIME_DIR é o diretório privado do usuário; não há TCP.
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/hyprmusica-"
            + Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE").split("_").pop() + ".sock"
        // Uma instância Socket por assinante.
        handler: Socket {
            id: client
            function publish(): void {
                if (connected) { write(root.service.pillJson + "\n"); flush(); }
            }
            // Um novo assinante recebe o estado atual, mesmo pausado.
            onConnectedChanged: if (connected) publish()
            // Socket não tem propriedade padrão para filhos: o Connections fica
            // numa propriedade. Cada mensagem termina em quebra de linha.
            property Connections listener: Connections {
                target: root.service
                function onPillJsonChanged(): void { client.publish(); }
            }
        }
    }
}
