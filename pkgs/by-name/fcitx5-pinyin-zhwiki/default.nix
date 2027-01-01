{
  nurpkgs.packages.fcitx5-pinyin-zhwiki = ./package.nix;
  nurpkgs.updater.fcitx5-pinyin-zhwiki = {
    script = pkgs: pkgs.writeShellApplication {
      name = "update-fcitx5-pinyin-zhwiki";
      runtimeInputs = with pkgs; [
        coreutils
        curl
        jq
        nix
      ];
      text = builtins.readFile ./update.sh;
    };
  };
}
