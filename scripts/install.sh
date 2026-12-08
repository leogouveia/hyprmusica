#!/usr/bin/env bash
# Instala o HyprMúsica num prefixo, para sistemas sem Nix (Arch, CachyOS…).
# Faz o mesmo que o package.nix: copia o QML, a CLI e o cliente da Waybar e
# fixa os caminhos do Quickshell e do jq. A configuração da sessão passa a
# chamar só `hyprmusica`, sem depender do clone de desenvolvimento.
#
#   scripts/install.sh [PREFIXO]          padrão: ~/.local
#   scripts/install.sh --uninstall [PREFIXO]
#
# Requer quickshell, jq, hyprctl e node no PATH; python3 só para a Waybar.
set -euo pipefail

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)

uninstall=false
if [[ ${1:-} == --uninstall ]]; then
  uninstall=true
  shift
fi
prefix=${1:-$HOME/.local}
share="$prefix/share/hyprmusica"
bin="$prefix/bin/hyprmusica"

if $uninstall; then
  rm -rf -- "$share"
  rm -f -- "$bin"
  printf 'Removido de %s\n' "$prefix"
  exit 0
fi

need() { command -v "$1" >/dev/null || { printf 'Falta o comando: %s\n' "$1" >&2; exit 1; }; }
need quickshell
need jq
need hyprctl
need node

# Mesmo teste que o build do Nix roda antes de instalar.
node "$repo/panels/music/test_selection.cjs" >/dev/null

# Instala numa pasta temporária e troca de uma vez, para o daemon nunca ver
# uma cópia pela metade.
staging=$(mktemp -d "$prefix/share/.hyprmusica.XXXXXX" 2>/dev/null) || {
  mkdir -p "$prefix/share"
  staging=$(mktemp -d "$prefix/share/.hyprmusica.XXXXXX")
}
trap 'rm -rf -- "$staging"' EXIT

cp -r "$repo/shell.qml" "$repo/panels" "$repo/components" "$repo/theme" "$staging/"
rm "$staging/panels/music/test_selection.cjs"
install -Dm755 "$repo/scripts/music-waybar.py" "$staging/scripts/music-waybar.py"
# Registra a revisão instalada, para diagnóstico.
git -C "$repo" describe --always --dirty >"$staging/VERSION" 2>/dev/null || echo unknown >"$staging/VERSION"

rm -rf -- "$share"
mv -- "$staging" "$share"
trap - EXIT

# Fixa os caminhos como o substituteInPlace do package.nix.
mkdir -p "$(dirname -- "$bin")"
sed -e "s|@share@|$share|" \
    -e "s|@quickshell@|$(command -v quickshell)|" \
    -e "s|@jq@|$(command -v jq)|" \
    "$repo/bin/hyprmusica" >"$bin.tmp"
chmod 755 "$bin.tmp"
mv -- "$bin.tmp" "$bin"

printf 'Instalado em %s (versão %s)\n' "$prefix" "$(cat "$share/VERSION")"
printf 'Reinicie o daemon para usar a nova versão: hyprmusica stop; hyprmusica ensure\n'
