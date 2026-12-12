# paseo 原地包装：以 --set-default 语义注入 PASEO_HOME（运行时展开）。
# paseo（CLI）与 paseo-server（进程管理器直启入口）各自独立解析 PASEO_HOME，
# 两个入口都要包。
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

  base = inputs.llm-agents.packages.${stdenv.hostPlatform.system}.paseo;
in
wrapWithEnvDefaults base [ "paseo" "paseo-server" ] {
  PASEO_HOME = "\${XDG_CONFIG_HOME:-\$HOME/.config}/paseo";
}
