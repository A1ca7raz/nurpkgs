# pi 原地包装：以 --set-default 语义注入 PI_CODING_AGENT_DIR（运行时展开）。
# 上游解析顺序：--agent-dir / PI_CODING_AGENT_DIR 优先，回退 ~/.pi/agent；
# 用户级内容全部位于 agent dir 下（项目级 .pi/ 在 cwd，不受影响）。唯一入口 bin/pi。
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

  base = inputs.llm-agents.packages.${stdenv.hostPlatform.system}.pi;
in
wrapWithEnvDefaults base [ "pi" ] {
  PI_CODING_AGENT_DIR = "\${XDG_CONFIG_HOME:-\$HOME/.config}/pi";
}
