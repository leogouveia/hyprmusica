# Pacote no formato do callPackage. O ~/.config/hypr/runtime.nix o constrói
# com o Nixpkgs da sessão; o flake.nix o reutiliza para nix build e develop.
{
  lib,
  stdenvNoCC,
  quickshell,
  jq,
  adwaita-icon-theme,
  nodejs,
}:

stdenvNoCC.mkDerivation {
  pname = "hyprmusica";
  version = "0.1.0";

  # Só os arquivos que o pacote usa. Documentação e testes ao vivo ficam fora,
  # e editá-los não muda o hash do pacote.
  src = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.unions [
      ./shell.qml
      ./panels
      ./components
      ./theme
      ./bin
      ./scripts/music-waybar.py
    ];
  };

  nativeBuildInputs = [ nodejs ];

  dontBuild = true;
  doCheck = true;
  checkPhase = ''
    runHook preCheck
    node panels/music/test_selection.cjs
    runHook postCheck
  '';

  installPhase = ''
    runHook preInstall

    share=$out/share/hyprmusica
    mkdir -p "$share"
    cp -r shell.qml panels components theme "$share/"
    rm "$share/panels/music/test_selection.cjs"
    install -Dm755 scripts/music-waybar.py "$share/scripts/music-waybar.py"

    # O NixOS não tem /usr/share/icons: os ícones vêm do Nixpkgs.
    substituteInPlace "$share/theme/Theme.qml" \
      --replace-fail "file:///usr/share/icons/Adwaita" \
                     "file://${adwaita-icon-theme}/share/icons/Adwaita"

    install -Dm755 bin/hyprmusica "$out/bin/hyprmusica"
    substituteInPlace "$out/bin/hyprmusica" \
      --replace-fail "@share@" "$share" \
      --replace-fail "@quickshell@" "${lib.getExe quickshell}" \
      --replace-fail "@jq@" "${lib.getExe jq}"
    patchShebangs "$out/bin"

    runHook postInstall
  '';

  meta = {
    description = "Widget de música MPRIS para o Hyprland em Quickshell";
    homepage = "https://github.com/leogouveia/hyprmusica";
    license = lib.licenses.mit;
    platforms = lib.platforms.linux;
    mainProgram = "hyprmusica";
  };
}
