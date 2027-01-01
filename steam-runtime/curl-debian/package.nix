# GameMaker depends on curl with debian versioning
{
  stdenv,
  lib,
  gnutls,
  nettle,
  cmake,
  openssl,
  pkg-config,
}:
let
  debianPatchesSource = builtins.fetchTarball {
    url = "https://snapshot.debian.org/archive/debian-archive/20250809T133719Z/debian/pool/main/c/curl/curl_7.88.1-10+deb12u6~bpo11+1.debian.tar.xz";
    sha256 = "sha256:08h0ssymdbs2aba6vynd45vnxlwz09pq25dwcbry31hdwgasx2di";
  };
  series = builtins.readFile "${debianPatchesSource}/patches/series";
  debianPatches = map (p: "${debianPatchesSource}/patches/${p}") (
    builtins.filter (
      line:
      builtins.isString line # for some reason the split string list contains substrings, and more lists? I don't really get it
      && builtins.substring 0 1 line != "#"
      && builtins.stringLength line != 0
    ) (builtins.split "\n" series)
  );
in
stdenv.mkDerivation {
  pname = "libcurl3-gnutls";
  version = "7.88.1-debian";
  src = builtins.fetchTarball {
    url = "https://github.com/curl/curl/releases/download/curl-7_88_1/curl-7.88.1.tar.gz";
    sha256 = "sha256:1442d7h013q9wlw3mxjkqihf6wxwmyf5yz88wq289fzj53ca1s03";
  };
  strictDeps = true;
  patches = debianPatches;
  nativeBuildInputs = [
    cmake
    pkg-config
  ];
  configureFlags = [
    "--enable-versioned-symbols"
    "--disable-manual"
  ];
  buildInputs = [
    gnutls
    openssl
    nettle
  ];

  # grab only what we need
  installPhase = ''
    mkdir -p $out/lib
    cp lib/libcurl.so $out/lib/libcurl-gnutls.so.4
  '';
}
