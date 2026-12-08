#!/bin/sh
# Uma instância por configuração e conexão Wayland, exclusiva do Hyprland.
# Compatível: launch.sh open (áudio); launch.sh music toggle (música).
# ABERTURA/COMANDOS: a Waybar chama este arquivo, que encaminha por IPC.
# Não recria a instância em cada clique e não configura players por conta própria.
set -eu
case ":${XDG_CURRENT_DESKTOP:-}:" in
    *:Hyprland:*|*:hyprland:*) ;;
    *) printf '%s\n' 'Estes painéis são exclusivos da sessão Hyprland.' >&2; exit 1 ;;
esac
# Resolve o caminho pela localização do script, não pelo diretório do terminal.
config_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
# Sem prefixo, preserva os comandos antigos do áudio. Com music/audio, shift
# consome o primeiro argumento e deixa a ação na posição 1.
target=audio
case "${1:-}" in audio|music) target=$1; shift ;; esac
action=${1:-toggle}
# ensure só garante a instância (usado pelo transporte da pill). stop encerra
# a configuração inteira: áudio e música compartilham o mesmo processo.
case "$action" in
    stop) exec quickshell kill --path "$config_dir" ;;
    ensure) exec quickshell --no-duplicate --daemonize --path "$config_dir" ;;
    toggle|open|close|play-pause|next|previous) ;;
    *) exit 2 ;;
esac
# Um lugar para traduzir CLI em métodos IPC. O 0 em action é um argumento
# numérico não utilizado por previous/next/play-pause, exigido pela assinatura.
call_panel() {
    case "$target:$action" in
        music:play-pause|music:next|music:previous)
            quickshell ipc --path "$config_dir" call music action "$action" 0 ;;
        music:close) quickshell ipc --path "$config_dir" call music close ;;
        music:toggle) quickshell ipc --path "$config_dir" call music toggleAt "$monitor" "$anchor_x" "$anchor_y" ;;
        music:open) quickshell ipc --path "$config_dir" call music openAt "$monitor" "$anchor_x" "$anchor_y" ;;
        audio:open|audio:close|audio:toggle)
            quickshell ipc --path "$config_dir" call audio "$action" "$monitor" "$anchor_x" "$anchor_y" ;;
        *) return 2 ;;
    esac
}
# anchor.py informa monitor e ponto do clique em coordenadas lógicas.
# O áudio usa o ponto para posicionar; a música fica no centro do monitor
# e usa a coordenada horizontal como origem de sua animação.
anchor=$(python3 "$config_dir/scripts/anchor.py")
monitor=$(printf '%s' "$anchor" | jq -r .monitor)
anchor_x=$(printf '%s' "$anchor" | jq -r .x)
anchor_y=$(printf '%s' "$anchor" | jq -r .y)
# Primeiro tenta a instância existente. Se não respondeu, inicia uma só
# (--no-duplicate) e aguarda até ~3 s o registro dos handlers IPC.
# Esse retry é de inicialização; não é polling de metadados/reprodução.
if call_panel 2>/dev/null; then exit 0; fi
quickshell --no-duplicate --daemonize --path "$config_dir"
attempt=0
while [ "$attempt" -lt 30 ]; do
    if call_panel 2>/dev/null; then exit 0; fi
    attempt=$((attempt + 1))
    sleep 0.1
done
printf '%s\n' 'Não foi possível iniciar o painel Quickshell.' >&2
exit 1
