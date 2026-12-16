# WinBridge for Linux

This preview targets **x86-64 Linux** with a graphical session (X11 or
XWayland), Python 3.10 or later, Tk and a trusted Linux Wine installation.
Use a Wine package with both 32- and 64-bit Windows support for Steam. The
download contains the launcher only. Wine, Steam, Microsoft files and games
are not distributed in it.

## Open the desktop

1. Install Python Tk (`python3-tk` on Ubuntu/Debian) and
   [Wine for your distribution](https://gitlab.winehq.org/wine/wine/-/wikis/Download).
2. Download `WinBridge-linux.pyz` and its `.sha256` file from the same
   [Linux preview release](https://github.com/b9nnpnvrdm-wq/WinBridge/releases).
   In that folder run the commands below.
3. In **Engine**, check that Wine and wineserver belong to the same installation.
   The paths and rendering controls are session settings. The Windows files
   and registry persist between sessions.

```sh
sha256sum -c WinBridge-linux.pyz.sha256
python3 WinBridge-linux.pyz
```

**Windows Apps** runs an EXE, including an EXE installer. Choose a fresh
environment directory per application. To launch an installed application,
select its EXE under that environment's `drive_c` and reuse the environment.
Only run trusted software. A Wine environment separates settings and is not a
security boundary. Keep Linux and macOS environments separate.

**Steam** uses its own environment. Obtain the Windows
[Steam installer from Valve](https://store.steampowered.com/about/), choose
it in Steam Setup, then select **Install Steam**. For standard installs, leave
the Steam.exe field empty. Click **Start Steam / game** with a blank App ID
for the client, or enter the numeric ID of a game in your library. If the UI
is black, exit Steam completely and try **Software rendering**. This only
changes browser flags. The macOS-specific modified loader is not used here.
An exit code of zero for a launch request does not establish that a game
started. Use Steam's Exit command to end the client.

**View log** displays the last 64 KiB of the selected launch log locally.
Logs and environments are stored under `$XDG_DATA_HOME/winbridge`, defaulting
to `~/.local/share/winbridge`. Treat logs as private. The desktop does not
upload them. The Linux preview currently lacks the Mac app's library,
Finder integration, built-in engine and MSI management.

## Test in a checkout

```sh
python3 linux/package.py
python3 dist/WinBridge-linux.pyz
python3 -m unittest discover -s tests -v
python3 -m winbridge run --wine "$(command -v wine)" \
  --wineserver "$(command -v wineserver)" \
  --prefix "$HOME/.local/share/winbridge/Example" /path/to/example.exe --windowed
```

Pass WinBridge options before the EXE. Anything after it is sent to the
Windows app. Omit `--wineserver` to use the default server behavior. The
desktop enables warm launches when both tools are detected in the same
directory. For initialized environments WinBridge asks the matching server
to stay available for 45 seconds after the last client exits. An existing
server keeps its own timeout. No running application is killed to change it.

## What the checks mean

The [Linux workflow](../.github/workflows/linux.yml) builds the executable
archive, cross-compiles small Windows programs with MinGW and opens the
desktop on Xvfb. It checks 32- and 64-bit timers, SHA-256, an offline TLS
ClientHello and a Direct3D 11 swap chain. The graphics check compiles
Shader Model 5 vertex and pixel shaders, draws a blue triangle, reads the
back buffer and calls Present over red and green backgrounds. Mesa exercises
the graphics API without measuring GPU speed. The [Apple Silicon
workflow](../.github/workflows/mac-graphics.yml) tests that same graphics
program against a specific Mac preview.

The timing check first initializes a disposable prefix, waits for its server
to exit, then measures a cold server and three more invocations separated by
six seconds. Times include the launcher and console program through exit.
They do not measure game loading, input latency or FPS.

The additional Steam check on the test branch or manual Linux workflow
downloads Valve's current installer and looks for a visible sign-in window
with varied interior pixels. It uses a disposable environment and stops
before account entry. Only run this on a fresh test machine. Neither a
painted window nor a successful graphics test verifies Rockstar sign-in,
GTA V gameplay or performance on an M4.

## First Linux preview results

The [published Linux archive](https://github.com/b9nnpnvrdm-wq/WinBridge/releases/tag/linux-preview-f2928dcc2718)
has SHA-256 `3341033d6d772f6e2e3791dded13f67a8fc130d77aa77bcc5172089c034bf0bb`.
On the [Ubuntu 24.04 release runner](https://github.com/b9nnpnvrdm-wq/WinBridge/actions/runs/49756434486)
with Wine 11, all 20 unit tests, desktop, both timers, offline crypto and
the D3D11 shader probe passed. The first timer launch including prefix setup
took 5726 ms. With that prefix initialized, the cold server took 515 ms and
the median repeat took 114 ms. The [Steam test](https://github.com/b9nnpnvrdm-wq/WinBridge/actions/runs/49752641457)
reached a visible Windows Steam sign-in window. No account was entered.
