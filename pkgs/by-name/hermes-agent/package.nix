# hermes-agent 原地包装：以 --set-default 语义注入 HERMES_HOME（运行时展开）。
# 上游默认 ~/.hermes；注意上游明确说 HERMES_HOME 里的字面 ~/$VAR 不安全
# （会相对 cwd 展开）——wrapper 在 shell 里展开后传入的已是绝对路径，正好规避。
# 三个入口 hermes / hermes-agent / hermes-acp 都要包。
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

  base = inputs.llm-agents.packages.${stdenv.hostPlatform.system}.hermes-agent;
in
wrapWithEnvDefaults base [ "hermes" "hermes-agent" "hermes-acp" ] {
  HERMES_HOME = "\${XDG_CONFIG_HOME:-\$HOME/.config}/hermes";
}
