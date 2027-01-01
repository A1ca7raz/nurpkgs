{ lib
, stdenv
, fetchFromGitHub
, autoreconfHook
, gettext
, libbsd
, openssl
, pkg-config
, nix-update-script
,
}:
stdenv.mkDerivation (finalAttrs: {
  pname = "mactelnet";
  version = "0.6.3";

  src = fetchFromGitHub {
    owner = "haakonnessjoen";
    repo = "MAC-Telnet";
    rev = "v${finalAttrs.version}";
    hash = "sha256-2vCzfAycrsr6oZkifp/fcs8Q8EixhfmcMttb8kMfn+k=";
  };

  nativeBuildInputs = [
    autoreconfHook
    gettext
    pkg-config
  ];

  buildInputs = [
    libbsd
    openssl
  ];

  configureFlags = [
    "--sysconfdir=/etc"
    "--without-config"
  ];

  passthru.updateScript = nix-update-script {
    extraArgs = [ "--flake" ];
  };

  meta = {
    description = "MAC Telnet client and server for MikroTik RouterOS and POSIX devices";
    homepage = "https://github.com/haakonnessjoen/MAC-Telnet";
    license = lib.licenses.gpl2Plus;
    mainProgram = "mactelnet";
    platforms = lib.platforms.linux;
  };
})
