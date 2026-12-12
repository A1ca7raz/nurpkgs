# paseo-desktop 原地包装：以 --set-default 语义注入 PASEO_HOME 与
# PASEO_ELECTRON_USER_DATA_DIR（运行时展开）。后者重定向 Electron userData
# （上游默认 ${XDG_CONFIG_HOME:-~/.config}/Paseo），与 daemon 的 PASEO_HOME 两套目录。
{
  lib,
  stdenv,
  symlinkJoin,
  makeWrapper,
  inputs
}:
let
  wrapWithEnvDefaults = import ../../_lib/wrap-with-env-defaults.nix {
    inherit lib symlinkJoin makeWrapper;
  };

  base = inputs.llm-agents.packages.${stdenv.hostPlatform.system}.paseo-desktop;
in
wrapWithEnvDefaults base [ "paseo-desktop" ] {
  PASEO_HOME = "\${XDG_CONFIG_HOME:-\$HOME/.config}/paseo";
  PASEO_ELECTRON_USER_DATA_DIR = "\${XDG_DATA_HOME:-\$HOME/.local/share}/paseo";
}
