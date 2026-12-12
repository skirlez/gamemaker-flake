# gamemaker-flake
A Nix flake for GameMaker, and for playing/building GameMaker games.

This flake has:
- Package outputs for different IDE versions
- A shell that can run GameMaker games not built for NixOS
- A shell that can run Igor for building from the terminal
- Support for VM and YYC building, with no setup required!
- A project builder output (W.I.P! See below)

This flake only targets `x86_64-linux` for now. If you want to add support for your platform, See 
[Contributing](#contributing)

Please see https://github.com/MichailiK/yoyo-games-runner-nix - without which this flake would have been way worse.

## Important
- All of the outputs depend on OpenSSL 1.0.2 (for some reason, this library is required to run GameMaker games), which has been EOL since 2019 and is considered insecure.
I don't think there's a flake equivalent for `nixpkgs.config.permittedInsecurePackages` list, so the flake doesn't require you to do anything for this library to be built and be used.
So I'm leaving this warning here. By using any of the outputs you are installing this insecure package.

- All old packages pull from https://github.com/skirlez/gamemaker-ubuntu-archive as GameMaker removed all of their old releases a while back.
(If you have any `.deb` files of old releases, please open an issue there!)

- In the event the `.deb` for a version is removed from GameMaker's servers, it will be uploaded to the archive and this flake will be updated to pull that version from there.

## Outputs

### IDE

There are many IDE package outputs under `packages.x86_64-linux`.

`ide-lts-2026` is currently on version v2026.1.1.34.

`ide-latest-beta` is currently on version v2026.200.0.1231.

The default package output is set to be the same as `ide-lts-2026`.

Note: You can choose whether to use the official Steam runtime, or a Nix-built mock. For every package listed here `packages.x86_64-linux.x`, you can instead access `packages.x86_64-linux.withOfficialSteamRuntime.x`.

Complete list:
```
LTS:
ide-lts-2026

Betas:
ide-latest-beta
ide-2023-400-0-324

Internal-Normal:
ide-2024-13-1-193
ide-2023-11-1-129
ide-2023-8-2-108
ide-2023-4-0-84
```

### Project builder

The project builder output is available in `packages.x86_64-linux.buildGameMakerProject`.

It only needs an attribute `src`. For more information, see the [builder](https://github.com/skirlez/gamemaker-flake/tree/main/builder) folder and it's README.

### Devshells
The devshell outputs are under devShells.x86_64-linux. The default is `igor`.

- `game`: Non-FHS shell, puts all required libraries for the runner in `LD_LIBRARY_PATH`. To use this to run a game not built for NixOS, you probably want to enable Nix-ld.
- `igor`: Minimal FHS environment required to run Igor.


### Internal-Normal packages
These builds without Beta branding exist or used to exist on GameMaker's servers. 
I happened to have more of these downloaded and archived than normal Betas.
It should be noted you're putting your project in the exact same risk as using a Beta IDE version, by using these versions. Always use source control!

### Using non-Beta runtimes with Beta IDE versions
You may have to do this for older versions.

Go to Preferences > Runtime Feeds, and click the Add button.
Fill the left field with whatever you want, and the right field with `https://gms.yoyogames.com/Zeus-Runtime.rss`.
There should now be a new entry under Runtime Feeds for stable runtimes. If you don't see any runtimes inside of it, make sure to press the refresh icon.
If you want, you can also access the LTS runtimes by adding an entry with `https://gms.yoyogames.com/Zeus-Runtime-LTS.rss`, or `https://gms.yoyogames.com/Zeus-Runtime-LTS2026.rss`

## HELP!!!
- If some of your project files from a Windows project refuse to load, try enabling "Case-Insensitive mode for project files" in Preferences > General Settings
- If the font for code sucks ass, you can switch it in Preferences > Text Editors > Code Editor > Colours > Default. I believe "Droid Sans Mono" is the default font from the Windows version but I don't remember. 
- If you can't see any of your system fonts and you're on NixOS, try enabling `fonts.fontDir.enable`.

## Technical Details

GameMaker requires the [Steam Runtime 1 'scout' SDK](https://gitlab.steamos.cloud/steamrt/scout/sdk) to run games. 
The Steam runtime is basically a collection of libraries and utilities packaged in an FHS file structure (so it has a `/bin`, `/usr`, `/lib`, and so on).

For some build tasks, GameMaker will invoke `chroot` to change the current root directory to the Steam runtime folder and perform the process there. These tasks include creating AppImages and YYC compilation.

This is particularly important, because running a game through the IDE is done by creating an AppImage and running it (and YYC is cool too).
So, there is a great motivation to see if this flake could take care of the Steam runtime setup automatically.

By default, a "mock" version of the Steam runtime is created using regular packages from Nixpkgs (and a few custom-made ones, see the openssl-debian and curl-debian folders).

The IDE packages have GameMaker run in its own FHS environment (using `pkgs.buildFHSEnv`), and in it, `/opt/steam-runtime` (the default directory GameMaker expects the Steam runtime to be in) is symlinked to that mock version.

You can still use the official Steam runtime, as specified in the IDEs section. I don't think there'll be any advantage/disadvantage. In fact, I'm not really sure why I implemented both options. 

## TODO
- There are a few libraries only needed for some versions of the IDE but not others, and those should only be included when necessary.
- The online manual doesn't work (middle-clicking any function just takes you to the start page). Switching to the offline manual and downloading it when prompted does, though.
- Audio playback in the IDE has crackles, for any file imported from a non .wav format
- ~~The IDE does not kill the currently running game process when pressing stop/play/debug~~
  This issue was fixed in the v2026.200.0.1217 Beta, will remove this line once it makes its way into LTS
- Have runtimes be managed by the flake
(Should be possible, would be cool. I imagine each IDE package would by default include the runtime package for Ubuntu matching that version, and you could override it with whatever you want)
- GMRT support (As in, without setup. Maybe its components could be made into Nix derivations if how the GameMaker Package Manager downloads them is understood) (I have no idea if it's possible to run GMRT the intended way with this flake. I tried for a bit but it seemed to not be Fun)

## License
This flake is licensed under the AGPLv3 license.

For the purpose of contributing to [Nixpkgs](https://github.com/NixOS/nixpkgs), you may use this code however you see fit, without attribution (I'm too lazy to submit a GameMaker package please do it for me).

## Contributing
Please contribute
