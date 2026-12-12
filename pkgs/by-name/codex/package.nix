# codex 原地包装：以 --set-default 语义注入 CODEX_HOME（运行时展开）。
# 只包 bin/codex；codex-code-mode-host、logs_client 经 libexec/ 真实路径
# 被 spawn，环境靠继承，无需包装。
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

  base = inputs.llm-agents.packages.${stdenv.hostPlatform.system}.codex;
in
wrapWithEnvDefaults base [ "codex" ] {
  CODEX_HOME = "\${XDG_CONFIG_HOME:-\$HOME/.config}/codex";
}
