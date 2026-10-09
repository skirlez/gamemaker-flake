{
  pkgs,
  runnerPackages,
}:
let

  yyc-clang = pkgs.llvmPackages.clangUseLLVM;
  # GameMaker expects clang-3.8 from the Steam runtime to build for YYC.
  # We make this wrapper script to point it to the latest clang instead, which seems to work, but as you can see below it requires a bit of a hack.
  clang38 = pkgs.writeShellScriptBin "clang-3.8" ''
    #!${pkgs.bash}/bin/bash
      
    # extra arguments:
    # -no-pie
    # fixed some error ide-2024-1400-4-986
    # 
    # -Wno-non-pod-varargs
    # this warning made compilation stop
            
    EXTRA="-no-pie -Wno-non-pod-varargs"

    # I'm not sure why but sometimes gamemaker emits this exact list of parameters and it requires fixing up
    if [[ "$*" == "-std=c++14 -m64 -O3 -Wno-deprecated-writable-strings -I Game -o out/pch.hpp.pch Game/pch.hpp -I . -DYYLLVM" ]]; then
      bash ${yyc-clang}/bin/clang -x c++-header $EXTRA "$@"
      exit
    fi
    bash ${yyc-clang}/bin/clang $EXTRA "$@"
  '';

  steamRuntimePackages =
    with pkgs;
    [
      bash # invokes /bin/bash
      coreutils # important
      glibc.bin # ldd

      # gamemaker requests this specifically for copying when creating the appimage
      libpulseaudio

      # uses it
      patchelf

      # yyc compilation
      gnumake
      binutils
      clang38
      glibc.out
      curl.out
    ]
    ++ runnerPackages;

  steamRuntimeMock = (
    pkgs.stdenvNoCC.mkDerivation {
      name = "steam-runtime-mock";
      dontUnpack = true;
      installPhase = ''
        mkdir $out

        for path in ${pkgs.lib.escapeShellArgs steamRuntimePackages}; do
          cd $path
          cp -r --no-preserve=mode . $out
        done

        # clang looks here during yyc compilation
        mkdir -p $out/usr/lib
        ln -s $out/lib $out/usr/lib/x86_64-linux-gnu

        chmod -R +rwx $out/bin
      '';
    }
  );

  steamRuntimeOfficial = builtins.fetchTarball {
    url = "https://repo.steampowered.com/steamrt-images-scout/snapshots/1.0.20261021.266054/com.valvesoftware.SteamRuntime.Sdk-amd64,i386-scout-sysroot.tar.gz";
    sha256 = "sha256-lbOpJhZUWahPHHd7+LzRYQnWPs68KqEtPMre3vRU4hg=";
  };
in
{
  mock = steamRuntimeMock;
  official = steamRuntimeOfficial;
}
