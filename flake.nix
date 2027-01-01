{
  description = "A flake for GameMaker, and for playing/building GameMaker games";
  inputs.nixpkgs.url = "https://channels.nixos.org/nixpkgs-unstable/nixexprs.tar.zst";

  outputs =
    { self, nixpkgs }:
    let
      system = "x86_64-linux";

      pkgs = import nixpkgs { inherit system; };

      getXorgSlop =
        pkgs: with pkgs; [
          libx11
          libxext
          libxrandr
          libxi
          libxfixes
          libxxf86vm
        ];

      # packages required to use igor
      getIgorPackages =
        pkgs:
        (with pkgs; [
          bash
          icu
          openssl
          ffmpeg
          zlib
          unzip
          zip
        ]);

      openssl-1-0 = pkgs.callPackage ./steam-runtime/openssl-debian/package.nix { };
      debian-curl = pkgs.callPackage ./steam-runtime/curl-debian/package.nix { };
      getRunnerPackages =
        pkgs:
        (with pkgs; [
          zlib
          libGL
          libGLU
          gcc.cc.lib
          openal

          openssl-1-0
          debian-curl

        ])
        ++ (getXorgSlop pkgs);

      # not yet working! hopefully I can make it work eventually
      gmrtPackages =
        pkgs:
        (with pkgs; [
          dotnetCorePackages.runtime_8_0-bin

          SDL2
          zstd
          libselinux
          libxcb
          libxrender
        ]);

      # used for packages the IDE expects to be appimages
      fakeAppImage =
        pkg:
        let
          name = builtins.head (builtins.attrNames (builtins.readDir "${pkg}/bin"));
        in
        pkgs.writeShellScriptBin name ''
          if [ "$1" = "--appimage-extract" ]; then
            mkdir -p squashfs-root/usr/bin
            ln -s -f ${pkg}/bin/${name} squashfs-root/usr/bin/${name}
            ln -s -f ${pkgs.patchelf}/bin/patchelf squashfs-root/usr/bin/patchelf
            exit
          fi
          [ "$1" = "--appimage-extract-and-run" ] && shift
          exec ${pkg}/bin/${name} "$@"
        '';

      # This returns a list of script packages, for each executable in the input package's bin folder,
      # and each script invokes its matching executable with LD_LIBRARY_PATH unset.
      wrapClearLibraryPath =
        pkg:
        let
          bin = "${pkgs.lib.getBin pkg}/bin";
          executableNames = (builtins.attrNames (builtins.readDir bin));
        in
        pkgs.lib.forEach executableNames (
          executable:
          (pkgs.writeShellScriptBin executable ''
            unset LD_LIBRARY_PATH
            exec ${bin}/${executable} "$@"
          '')
        );

      getIdeLibraries =
        pkgs:
        with pkgs;
        [
          # on LTS 2026, needs these to boot:
          icu
          libpulseaudio
          openssl
          libpng
          brotli
          zlib
          libGL

          # 2024.13:
          openal

          # 2023.4:
          freetype
          gtk3

          # maybe we don't need you
          libGLU
          bzip2

          # it just expects you to have these on your system when running games i guess
          alsa-lib
          pipewire
          e2fsprogs
          libgpg-error
          gmp

          zenity

        ]
        ++ (getXorgSlop pkgs);

      appimagetool = pkgs.callPackage ./appimagetool/package.nix { };
      getIdePackages =
        {
          pkgs,
          wrappedClearLibraryPath,
        }:
        let
          wrapOrIdentity = if wrappedClearLibraryPath then wrapClearLibraryPath else (x: [ x ]);

          binaries =
            with pkgs;
            [
              file
              (fakeAppImage appimagetool) # appimagetool
              squashfs-tools # mksquashfs
              desktop-file-utils # desktop-file-validate
              zip
              unzip
            ]
            # we must clear LD_LIBRARY_PATH for linuxdeploy and bash when the official steam runtime is used,
            # otherwise, they look for libraries in the steam runtime before the steam store, which causes issues (GLIBC version)
            ++ (wrapOrIdentity (fakeAppImage linuxdeploy))
            # JANK ALERT: pkgs.buildFHSEnv has its own bash version. We need higher priority
            ++ builtins.map pkgs.lib.hiPrio (wrapOrIdentity pkgs.bash);
        in
        (binaries ++ (getIdeLibraries pkgs));

      steamRuntimes = import ./steam-runtime/steam-runtime.nix {
        inherit pkgs;
        runnerPackages = (getRunnerPackages pkgs);
      };

      # Returns an attribute set with all "variants" of an IDE package.
      # Right now there's just 2 variants: One where the official Steam runtime is used, and one where
      # the mock is used.
      makeGameMakerPackageVariants =
        {
          version,
          hash,
          useArchive ? true,
          type ? "beta",
          ltsYear ? "",
        }:
        {
          default = makeGameMakerPackage {
            inherit version;
            inherit hash;
            inherit useArchive;
            inherit type;
            inherit ltsYear;
            useOfficialSteamRuntime = false;
          };
          withOfficialSteamRuntime = makeGameMakerPackage {
            inherit version;
            inherit hash;
            inherit useArchive;
            inherit type;
            inherit ltsYear;
            useOfficialSteamRuntime = true;
          };
        };

      makeGameMakerPackage =
        {
          version,
          hash,
          useArchive,
          type,
          ltsYear,
          useOfficialSteamRuntime,
        }:
        let
          steamRuntime = if useOfficialSteamRuntime then steamRuntimes.official else steamRuntimes.mock;

          prefix =
            if type == "beta" then
              "Beta-"
            else if type == "lts" then
              "LTS${ltsYear}-"
            else
              "";

          suffix =
            if type == "beta" then
              "-Beta"
            else if type == "lts" then
              "-LTS${ltsYear}"
            else
              "";

          displayNameInsert =
            if type == "beta" then
              "Beta "
            else if type == "lts" then
              "LTS ${ltsYear} "
            else
              "";
          ideUnwrapped = pkgs.stdenvNoCC.mkDerivation {
            pname = "gamemaker-unwrapped";
            inherit version;

            src =
              if useArchive then
                pkgs.fetchurl {
                  url = "https://github.com/skirlez/gamemaker-ubuntu-archive/releases/download/v${version}/GameMaker-${prefix}${version}.deb";
                  sha256 = hash;
                }
              else
                pkgs.fetchurl {
                  url = "https://gms.yoyogames.com/GameMaker-${prefix}${version}.deb";
                  sha256 = hash;
                };

            nativeBuildInputs = with pkgs; [
              dpkg
              makeWrapper
              autoPatchelfHook
            ];
            dontAutoPatchelf = true;
            dontStrip = true;

            # we only want to patchelf this native libraries folder,
            # it seems to mess up on the .NET dlls
            fixupPhase = ''
              runHook preFixup
              autoPatchelf $out/bin/x86_64/Vendor
              runHook postFixup
            '';

            buildInputs = (getIdeLibraries pkgs);
            strictDeps = true;
            dontUnpack = true;
            installPhase = ''
              runHook preInstall
              temp=$(mktemp -d)
              dpkg -x $src $temp
              rm -rf $temp/opt/GameMaker${suffix}/armv7l
              rm -rf $temp/opt/GameMaker${suffix}/aarch64
              mkdir -p $out
              mv $temp/opt/GameMaker${suffix} $out/bin
              runHook postInstall
            '';
          };
          icon = (
            pkgs.makeDesktopItem {
              name = "gamemaker-${version}";
              exec = "gamemaker-${version}";
              icon = "gamemaker-${version}";
              desktopName = "GameMaker ${displayNameInsert}v${version}";
              categories = [ "Development" ];
              comment = "2D Game Engine IDE";
              startupWMClass = "GameMaker";
            }
          );
          ide = (
            pkgs.buildFHSEnv {
              name = "gamemaker-${version}";
              inherit version;
              targetPkgs =
                pkgs:
                getIdePackages {
                  inherit pkgs;
                  wrappedClearLibraryPath = useOfficialSteamRuntime;
                };

              extraInstallCommands = ''
                mkdir -p $out/share/applications
                mkdir -p $out/share/icons/hicolor/256x256/apps
                cp ${ideUnwrapped}/bin/GameMaker.png $out/share/icons/hicolor/256x256/apps/gamemaker-${version}.png

                cp ${icon}/share/applications/* $out/share/applications
              '';
              extraBuildCommands = ''
                mkdir -p $out/opt/steam-runtime
                cd ${steamRuntime}
                find . -maxdepth 1 -mindepth 1 -type d -exec ln -s "${steamRuntime}/{}" "$out/opt/steam-runtime/{}" \;
                rm -f $out/opt/steam-runtime/tmp
                mkdir -p $out/opt/steam-runtime/tmp
                mkdir -p $out/opt/steam-runtime/nix/store
              '';

              extraBwrapArgs =
                # We cannot simply symlink to the nix store because
                # one gamemaker chroots into the steam runtime, that symlink point "outside" root,
                # which does not work. So we bind it with bubblewrap instead
                [
                  "--ro-bind"
                  "/nix/store"
                  "/opt/steam-runtime/nix/store"
                ];
              profile = ''
                export PATH=$PATH:/bin:/usr/bin
                export LD_LIBRARY_PATH=$LD_LIBRARY_PATH:/lib
                export LD_LIBRARY_PATH=$LD_LIBRARY_PATH:/usr/lib
                export LD_LIBRARY_PATH=$LD_LIBRARY_PATH:/usr/lib/x86_64-linux-gnu
                export LD_LIBRARY_PATH=$LD_LIBRARY_PATH:/lib/x86_64-linux-gnu 
              '';
              runScript = ''
                bash ${ideUnwrapped}/bin/GameMaker
              '';
            }
          );
        in
        ide;

      gameShell = pkgs.mkShell {
        shellHook = ''
          export LD_LIBRARY_PATH=${pkgs.lib.makeLibraryPath (getRunnerPackages pkgs)};
        '';
      };
      igorFHSEnv = pkgs.buildFHSEnv {
        name = "igor-env";
        targetPkgs =
          pkgs:
          getIdePackages {
            inherit pkgs;
            wrappedClearLibraryPath = false;
          };
      };
      igorShell = pkgs.mkShell {
        shellHook = ''
          exec ${igorFHSEnv}/bin/igor-env
        '';
      };
      ideLockfile = builtins.fromJSON (builtins.readFile ./ides.lock);
      ides = {
        ide-2023-4-0-84 = makeGameMakerPackageVariants {
          version = "2023.4.0.84";
          hash = "024z7ybljd63np14ny3r55knr2cc2b3zlafl73yzk9xj1sa1ldr5";
          type = "internal-normal";
        };
        ide-2023-8-2-108 = makeGameMakerPackageVariants {
          version = "2023.8.2.108";
          hash = "0r64ipsky8azk9vqlxf31kc74af5hplm5n7n2k5z14cycnmiryk4";
          type = "internal-normal";
        };
        ide-2023-11-1-129 = makeGameMakerPackageVariants {
          version = "2023.11.1.129";
          hash = "16gqpczwr1jas4r95wc5a5qjqsb9clpshi66h2g6l89dgd722sr8";
          type = "internal-normal";
        };

        ide-2024-13-1-193 = makeGameMakerPackageVariants {
          version = "2024.13.1.193";
          hash = "sha256-Vjflzn6r5Quy+NldjGw/ZXiNyNeDpj7+FjD0i/FDG/s=";
          type = "internal-normal";
        };

        /*
          as far as i can tell this version is straight up broken
          ide-2024-1300-0-785 = (makeGamemakerPackage { version = "2024.1300.0.785"; hash="1kygsajq3jgsjfrwsqhy8ss9r3696p4yag86qlrqdfr4kjrjdgdh"; use-archive=false; }).env;
        */
        ide-2023-400-0-324 = makeGameMakerPackageVariants {
          version = "2023.400.0.324";
          hash = "08zz0ff7381259kj2gnnlf32p5w8hz6bqhz7968mw0i7z0p6w8hc";
          type = "beta";
        };
        ide-latest-beta = makeGameMakerPackageVariants (
          {
            type = "beta";
            useArchive = false;
          }
          // ideLockfile.beta
        );
        ide-lts-2026 = makeGameMakerPackageVariants (
          {
            type = "lts";
            ltsYear = "2026";
            useArchive = false;
          }
          // ideLockfile.lts-2026
        );
      };
      builder =
        {
          src,
          runtimeVersion ? "",
          configuration ? "Default",
        }:
        import ./builder/builder.nix {
          projectFolder = src;
          providedRuntimeVersion = runtimeVersion;
          inherit configuration;
          runnerPackages = (getRunnerPackages pkgs);
          inherit pkgs;
        };

    in
    {
      devShells.x86_64-linux = {
        default = igorShell;
        igor = igorShell;
        game = gameShell;
      };

      packages.x86_64-linux = {
        buildGameMakerProject = builder;
        default = ides.ide-lts-2026.default;
        withOfficialSteamRuntime = (builtins.mapAttrs (name: value: value.withOfficialSteamRuntime) ides);
      }
      // (builtins.mapAttrs (name: value: value.default) ides);

      formatter.x86_64-linux = nixpkgs.legacyPackages.${system}.nixfmt-tree;
    };
}
