{ inputs, lib, ... }:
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
        inherit (llm-agents.packages.${pkgs.stdenv.hostPlatform.system})
          cli-proxy-api
          codex
          herdr
          hermes-agent
          kimi-code
          paseo
          paseo-desktop
          pi
          skills
        ;

        inherit (niri-nix.packages.${pkgs.stdenv.hostPlatform.system})
          niri-unstable
          xwayland-satellite-unstable
        ;

        noctalia-unstable = noctalia.packages.${pkgs.stdenv.hostPlatform.system}.default;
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
