{
  fetchurl,
  lib,
  stdenv,
}:
let
  source = import ./version.nix;
in
stdenv.mkDerivation {
  pname = "fcitx5-pinyin-zhwiki";
  inherit (source) version;
  src = fetchurl {
    inherit (source) url hash;
  };
  dontUnpack = true;
  installPhase = ''
    install -Dm644 $src $out/share/fcitx5/pinyin/dictionaries/zhwiki.dict
  '';

  meta = with lib; {
    description = "zhwiki dictionary for fcitx5-pinyin and rime";
    homepage = "https://github.com/felixonmars/fcitx5-pinyin-zhwiki";
    license = licenses.unlicense;
  };
}
