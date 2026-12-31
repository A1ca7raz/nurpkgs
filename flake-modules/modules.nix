{ lib, inputs, self, ... }:
let
  inherit (lib) mkDefault;
  
  nixConfig = {
    extra-substituters = [
      "https://a1ca7raz-nur.cachix.org"
      "https://cache.numtide.com"
      "https://niri-nix.cachix.org"
      "https://nix-community.cachix.org"
      "https://noctalia.cachix.org"
    ];

    extra-trusted-public-keys = [
      "a1ca7raz-nur.cachix.org-1:twTlSh62806B8lfG0QQzge4l5srn9Z8/xxyAFauOZnQ="
      "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
      "niri-nix.cachix.org-1:SvFtqpDcf7Sm1SMJdby1/+Y+6f3Yt3/3PMcSTKPJNJ0="
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
      "noctalia.cachix.org-1:pCOR47nnMEo5thcxNDtzWpOxNFQsBRglJzxWPp3dkU4="
    ];
  };
in {
  flake.nixosModules = with inputs; {
    colmena = colmena.nixosModules.deploymentOptions;
    disko = disko.nixosModules.disko;
    dsh = dsh-nix.nixosModules.default;
    # TODO: https://github.com/NousResearch/hermes-agent/blame/main/nix/nixosModules.nix
    # hermes = hermes-agent.nixosModules.default;
    home-manager = home-manager.nixosModules.home-manager;
    impermanence = impermanence.nixosModules.impermanence;
    lanzaboote = lanzaboote.nixosModules.lanzaboote;
    niri = { pkgs, lib, ... }: {
      imports = [
        niri-nix.nixosModules.default
      ];

      programs.niri.package = mkDefault pkgs.niri-unstable;
    };
    noctalia-greeter = { pkgs, ... }: {
      imports = [
        "${noctalia-greeter}/nix/nixos-module.nix"
      ];

      services.displayManager.noctalia-greeter.package = mkDefault pkgs.noctalia-greeter-unstable;
    };
    quadlet = quadlet-nix.nixosModules.quadlet;
    sops = sops-nix.nixosModules.sops;

    umbriel = { pkgs, ... }: {
      imports = [
        umbriel.nixosModules.default
      ];

      programs.umbriel.package = mkDefault pkgs.umbriel;
    };
    
    default = { ... }: {
      nix.settings = nixConfig;

      nixpkgs.overlays = [
        self.overlays.default
      ];
    };
  };

  flake.homeModules = with inputs; {
    niri = { pkgs, ... }: {
      imports = [
        niri-nix.homeModules.default
      ];

      wayland.windowManager.niri.package = mkDefault pkgs.niri-unstable;
      wayland.windowManager.niri.settings.xwayland-satellite.path = mkDefault (lib.getExe pkgs.xwayland-satellite-unstable);
    };
    dsh = dsh-nix.homeModules.default;
    quadlet = quadlet-nix.homeManagerModule.quadlet;
    sops = sops-nix.homeManagerModule;

    noctalia = { pkgs, ... }: {
      imports = [
        noctalia.homeModules.default
      ];

      programs.noctalia.package = pkgs.noctalia-unstable;
      programs.noctalia.settings.plugins.source = [
        {
          name = "official";
          kind = "path";
          location = "${noctalia-plugins}";
          enabled = true;
        }
      ];
    };

    umbriel = { pkgs, ... }: {
      imports = [
        umbriel.homeModules.default
      ];

      programs.umbriel.package = mkDefault pkgs.umbriel;
    };
  };

  flake.lib = inputs.nix-std.lib;

  flake.overlays.default = final: prev:
    self.packages.x86_64-linux;
}
