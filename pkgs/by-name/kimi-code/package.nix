# kimi-code 原地包装：以 --set-default 语义注入 KIMI_CODE_HOME（运行时展开）。
# 上游解析顺序：KIMI_CODE_HOME 优先，回退 ~/.kimi-code。唯一入口 bin/kimi。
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

  base = inputs.llm-agents.packages.${stdenv.hostPlatform.system}.kimi-code;
in
wrapWithEnvDefaults base [ "kimi" ] {
  KIMI_CODE_HOME = "\${XDG_CONFIG_HOME:-\$HOME/.config}/kimi-code";
}
