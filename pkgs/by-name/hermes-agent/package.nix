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

  upstream = inputs.llm-agents.packages.${stdenv.hostPlatform.system}.hermes-agent;

  # Modal 1.6.2 pins its wheel builder to setuptools 83. Keep the workaround
  # local to Hermes and drop it once nixpkgs updates Modal.
  modalDeps = upstream.unwrapped.optional-dependencies.modal or [ ];
  needsFix = dep:
    dep.pname or "" == "modal" && dep.version == "1.6.2"
    && lib.versions.major upstream.unwrapped.python.pkgs.setuptools.version == "84";
  fixModal = dep:
    if needsFix dep then dep.overridePythonAttrs (old: {
      postPatch = (old.postPatch or "") + ''
        substituteInPlace pyproject.toml \
          --replace-warn 'setuptools>=83,<84' 'setuptools>=83,<85'

        # Use Modal's existing flaky plugin for the two races observed on
        # Linux: shared asyncio loop cleanup and the 10 ms tail startup wait.
        sed -i '/^def test_app_create_bad_environment_name_error(/i @pytest.mark.flaky(max_runs=3)' test/app_test.py
        sed -i '/^async def test_open_files_error_annotation(/i @pytest.mark.flaky(max_runs=3)' test/volume_test.py
      '';
    }) else dep;
  # The 1.1.2 release still declares 1.0.6 in pyproject.toml and pins
  # httptools <0.9. Keep nixpkgs' metadata and runtime dependency checks.
  fixRelease = (upstream.version or "") == "1.1.2";
  fixHttp = (upstream.unwrapped.python.pkgs.httptools.version or "") == "0.9.0";
  unwrapped =
    if fixRelease then upstream.unwrapped.overridePythonAttrs (old: {
      pname = "hermes-agent";
      postPatch = old.postPatch + ''
        substituteInPlace pyproject.toml \
          --replace-fail 'version = "1.0.6"' 'version = "${old.version}"'
      '';
      pythonRelaxDeps = old.pythonRelaxDeps ++ lib.optional fixHttp "httptools";
    }) else upstream.unwrapped;
  fixExtras = lib.any needsFix modalDeps;
  base =
    if fixRelease || fixExtras then
      upstream.override {
        hermes-agent-unwrapped = unwrapped // lib.optionalAttrs fixExtras {
          optional-dependencies = unwrapped.optional-dependencies // {
            modal = map fixModal modalDeps;
          };
        };
      }
    else upstream;
in
wrapWithEnvDefaults base [ "hermes" "hermes-agent" "hermes-acp" ] {
  HERMES_HOME = "\${XDG_CONFIG_HOME:-\$HOME/.config}/hermes";
}
