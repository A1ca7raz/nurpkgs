# 原地包装：symlinkJoin + makeWrapper，用 --run 注入运行时展开的 export 行，
# 语义等价 --set-default（外层 ${VAR-...}：已设为空仍算已设）。
# envDefaults 的值是构建期不转义、运行时才展开的 shell 片段，
# 可用 $HOME / $XDG_* / ~；XDG 回退请写 ${XDG_*:-$HOME/...}（空值等同未设）。
# 只包装 bins 列出的入口，其余 bin 保持原样 symlink。
{ lib, symlinkJoin, makeWrapper }:

base: bins: envDefaults:

let
  inherit (lib)
    concatMapStringsSep
    escapeShellArgs
    concatMap
    mapAttrsToList
  ;

  exportLine = name: value:
    "export ${name}=\"\${${name}-${value}}\"";

  runLines = mapAttrsToList exportLine envDefaults;
in
symlinkJoin {
  name = "${base.name}-wrapped";
  paths = [ base ];
  nativeBuildInputs = [ makeWrapper ];
  postBuild = concatMapStringsSep "\n" (bin: ''
    wrapProgram $out/bin/${bin} \
      ${escapeShellArgs (concatMap (l: [ "--run" l ]) runLines)}
  '') bins;
  passthru.unwrapped = base;
  meta = base.meta;
}
