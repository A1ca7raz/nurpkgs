{ inputs, ... }:
{
  perSystem = { pkgs, system, self', ... }:
    let
      mkBundle = name: apps: {
        "bundle_${name}" = pkgs.stdenv.mkDerivation {
          name = "${name}-bundle";
          srcs = with builtins; filter isAttrs (attrValues apps);

          phases = [ "installPhase" ];
          installPhase = ''
            mkdir -p $out
            for _src in $srcs; do
              [[ -e "$out/$(basename $_src)" ]] || ln -s "$_src"  "$out/$(basename $_src)"
            done
          '';
        };
      };

      externalPackages = with inputs; {
        inherit (llm-agents.packages.${system})
          herdr
          skills
        ;

        inherit (dsh-nix.packages.${system})
          dsh                    # CLI（web profile 也由它启动）
          dsh-desktop-official   # 桌面版（dsh-desktop 是它的别名，勿重复）
          dsh-runtime            # 必须：所有客户端的运行时闭包都引用它
        ;
        dsh-web = dsh-nix.legacyPackages.${system}.presets.web;         # web 版
        dsh-web-ui = dsh-nix.legacyPackages.${system}.presets.web-ui;   # web + 主题组件

        luciole-unstable = luciole.packages.${system}.default;

        niri-unstable = niri-unstable.packages.${system}.niri;

        noctalia-greeter-unstable = noctalia-greeter.packages.${system}.default;

        noctalia-unstable = noctalia.packages.${system}.default;

        umbriel = umbriel.packages.${system}.default;
        
        xdg-desktop-portal-umbriel = umbriel.packages.${system}.xdg-desktop-portal-umbriel;
        
        xwayland-satellite-unstable = xwayland-satellite-unstable.packages.${system}.default;
      };

      cachedPackages = {
        inherit (pkgs)
          unrar
          veracrypt
          wpsoffice
          teamspeak_server
        ;
      };
    in {
      packages = externalPackages;
      legacyPackages = cachedPackages;
      checks =
        mkBundle "lanzaboote" inputs.lanzaboote.packages.${system} //
        mkBundle "sops-nix" {
          inherit (inputs.sops-nix.packages.${system})
            sops-install-secrets
            sops-init-gpg-key
            sops-pgp-hook
            sops-import-keys-hook
          ;
        }
      ;
    };
}
