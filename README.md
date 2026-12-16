# WinBridge

WinBridge is an Apple Silicon-first project for running Windows applications and games on macOS using Wine and graphics translation. The repository contains development diagnostics, the technical design, and an experimental Windows Steam launcher that uses a supplied Wine runtime. Steam gameplay on macOS remains unverified.

## Open the Mac app

WinBridge has a native graphical preview for Apple Silicon and macOS 14 or
later. Download the macOS preview ZIP from [GitHub Releases](https://github.com/b9nnpnvrdm-wq/WinBridge/releases),
unzip it, and double-click `WinBridge.app`. First-run setup asks which Wine
engine to use. Change it later in **WinBridge → Settings** (⌘,). In Finder,
Control-click an EXE and choose **Open With → WinBridge** to open it and save
it to the library. Drag EXEs onto **Windows Apps** to add them for later.
The **Windows Apps** tab runs Windows EXEs,
installs through EXE or MSI, and uninstalls MSI packages. Create a separate
profile for each app to keep its Windows files and registry isolated. The
**Steam** tab guides you through Steam Setup and launching by App ID. Windows
processes use the included [Wine 11.0](docs/bundled-wine.md) under Rosetta.
The app does not require Python. [Automatic update setup](docs/automatic-updates.md)
describes how signed releases reach existing installations.

The preview is ad hoc signed. Developer ID signing and Apple notarization
are pending. See [macOS packaging and download publishing](docs/macos-preview.md)
for the build and GitHub Pages setup.

## Open the Linux preview

Download `WinBridge-linux.pyz` from [Releases](https://github.com/b9nnpnvrdm-wq/WinBridge/releases)
and run `python3 WinBridge-linux.pyz` on x86-64 Linux with Python 3.10+, Tk
and Wine. The desktop runs Windows EXEs, installs Windows Steam and can send
game requests to the client. [Setup, performance tests and limitations](docs/linux.md).

## Run the development diagnostics

From the repository root on Linux or macOS with Python 3.10 or later:

```sh
python3 -m winbridge inspect-pe '/path/to/application.exe'
python3 -m winbridge probe-wine --wine '/path/to/trusted/wine'
python3 -m unittest discover -s tests -v
```

Successful commands write a JSON object to stdout. Errors go to stderr and return a nonzero status. The Wine command searches PATH when no executable is supplied. Use a trusted executable, since the probe runs it with `--version`. The version result describes a loader invocation. The PE result describes the machine field and image headers, so hybrid payloads and the architectures of bundled programs can require further inspection. MSI packages require separate inspection.

## Try Windows Steam on macOS

Use a trusted Darwin Wine build with x86 and x86-64 guest support, its required
dependencies, and Rosetta if the loader is x86-64. Get Windows Steam Setup from
[Valve](https://store.steampowered.com/about/). Run from the repository root and
replace the Wine path with the loader from your build.

```sh
wine_loader='/absolute/path/to/wine'
steam_prefix="$HOME/Library/Application Support/WinBridge/Steam"
mkdir -p "$(dirname "$steam_prefix")"
python3 -m winbridge steam-install "$HOME/Downloads/SteamSetup.exe" \
  --wine "$wine_loader" --prefix "$steam_prefix"
```

Let Steam update, sign in, and install a Windows game you can access. If Steam
is closed, start it with `steam-launch` and omit the App ID. Use the actual
`Steam.exe` path if you changed the install directory.

```sh
steam_client="$steam_prefix/drive_c/Program Files (x86)/Steam/Steam.exe"
game_app_id='YOUR_NUMERIC_APP_ID'
python3 -m winbridge steam-launch "$steam_client" \
  --wine "$wine_loader" --prefix "$steam_prefix" --app-id "$game_app_id"
```

The command forwards Valve's `-applaunch` argument and returns the Wine
process status. Confirm the game reaches its main menu and renders gameplay.
An already running Steam client can accept the request and run the game in
another process. The supplied Wine build and prefix determine graphics support.

## Repository layout

- `winbridge/` contains the portable diagnostics and Steam launcher.
- `tests/` contains generated PE fixtures and process tests. No Windows binaries are included.
- [Architecture and upstream research](docs/architecture.md)
- [Development roadmap and validation gates](docs/roadmap.md)

GTA V Legacy Story Mode is the first demanding game target.
See the [M4 Mac mini validation guide](docs/gta-v-m4.md) for the Steam App ID,
graphics backend comparison, and frame-time analysis.

[Compatibility roadmap review](docs/compatibility-roadmap-review.md) tracks what this preview implements and what still requires engine work.
[Windows API interoperability](docs/windows-api-compatibility.md) covers the Windows and WinBridge behavior comparison, component licensing, and per-profile overrides.

With Steam already open through WinBridge, enter a game App ID and use
**Launch Game** to send the request to the open client. Fully exit Steam
first if you changed rendering or Metal HUD settings. New built-in-engine
setups use both sign-in rendering options by default.

For Steam update errors, use **Quit Steam**, then **Repair Steam Environment**
in the Steam tab before opening the client again. Repair runs the engine's
configuration update in place after saving its existing Windows registry files.
For a black Steam sign-in window, quit Steam, enable **Use alternative Steam
sign-in rendering** with the built-in engine, and reopen Steam. Keep **Use
software rendering for the Steam interface** enabled for this test.
**Open Steam Logs** shows the client-side bootstrap and browser logs.

## Steam sign-in on Mac

In 0.5.4, Finder and Windows Apps route an installed Steam.exe to the
Steam tab with its existing Windows environment. This uses the Steam tab's
engine and browser settings and skips any saved game ID. SteamSetup.exe
opens setup instructions instead. Steam's background helpers are not
standalone clients.

If the window is black, fully quit Steam first. Select the built-in engine
in Settings and choose **Steam → Find Installed Steam**. Pick your installation
if prompted, then **Open Steam for Sign-In**. This turns on both rendering
options. The search checks the selected environment, the default Steam
folder and known application profiles. For a custom installation outside
drive_c, explicitly select the matching environment and Steam.exe.

## Preview 0.5.3 testing notes

If Steam finishes an update and closes without returning, wait for it to
exit and choose **Open Steam** again. The [Mac sign-in test](https://github.com/b9nnpnvrdm-wq/WinBridge/actions/runs/49760449234)
needed one reopen before it detected a painted login window. The test
automates this retry. The app leaves it to you. An
[earlier run](https://github.com/b9nnpnvrdm-wq/WinBridge/actions/runs/49757918818)
also logged a division-by-zero crash. Startup reliability remains under test.

The [Direct3D 11 to Metal experiment](experiments/dxmt/README.md) had
different results on two Mac runners. Neither preview includes DXMT.
Account sign-in and GTA V gameplay remain unverified.
