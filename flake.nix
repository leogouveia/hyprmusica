{
  description = "HyprMúsica, widget de música MPRIS para o Hyprland";

  # Mesma revisão do NixOS da máquina e do HyprGuia. O flake.lock a registra.
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/dd3cfcafd3168dacca0c76edcb40f60247041ade";

  outputs =
    { nixpkgs, ... }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
    in
    {
      packages.${system}.default = pkgs.callPackage ./package.nix { };

      # Ferramentas para rodar a configuração direto do repositório e os testes.
      # O teste ao vivo usa PyGObject para criar um player MPRIS descartável.
      devShells.${system}.default = pkgs.mkShell {
        packages = [
          pkgs.quickshell
          pkgs.jq
          pkgs.nodejs
          (pkgs.python3.withPackages (ps: [ ps.pygobject3 ]))
        ];
        # Um GI_TYPELIB_PATH herdado pode apontar para outra versão da GLib e
        # quebrar o PyGObject: register_object passa a recusar funções Python.
        shellHook = "unset GI_TYPELIB_PATH";
      };
    };
}
