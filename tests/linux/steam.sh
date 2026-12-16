#!/usr/bin/env bash
# Only run on a fresh test machine. Never shut down the user's Wine session.
set -euo pipefail
work=$(mktemp -d)
export WINEPREFIX="$work/steam"
cleanup() {
    wineserver -k || true
    timeout 15s wineserver -w || true
}
trap cleanup EXIT
curl -fsSL --retry 2 https://cdn.fastly.steamstatic.com/client/installer/SteamSetup.exe -o "$work/SteamSetup.exe"
launcher=("$PWD/dist/WinBridge-linux.pyz")
engine=(--wine "$(command -v wine)" --prefix "$WINEPREFIX")
"${launcher[@]}" steam-install "$work/SteamSetup.exe" "${engine[@]}" --silent >"$work/setup.log" 2>&1 &
client="$WINEPREFIX/drive_c/Program Files (x86)/Steam/Steam.exe"
for attempt in {1..60}; do
    if [[ -s "$client" ]]; then break; fi
    sleep 2
done
if [[ ! -s "$client" ]]; then
    tail -30 "$work/setup.log"
    echo "::error::Steam setup failed to create Steam.exe"
    exit 1
fi
echo "Windows Steam installed."
sleep 5
cleanup
"${launcher[@]}" steam-launch "$client" "${engine[@]}" --software-rendering >"$work/launch.log" 2>&1 &
logs="$(dirname "$client")/logs"
for attempt in {1..90}; do
    window=$(xdotool search --onlyvisible --name '^Sign in to Steam$' | head -1 || true)
    if [[ -n "$window" ]]; then
        # Inspect the interior of this new, signed-out test window in memory.
        # Leave time for the login form to paint. Never publish screenshots.
        colors=$(import -window "$window" -crop '80%x60%+60+85' -depth 8 ppm:- 2>/dev/null |
            convert ppm:- -format '%k' info: || true)
        if [[ "$colors" =~ ^[0-9]+$ ]] && ((colors > 100)); then
            echo "Steam sign-in window visible. Interior color count $colors."
            exit 0
        fi
    fi
    sleep 4
done
tail -25 "$work/launch.log"
for log in bootstrap_log.txt webhelper.txt cef_log.txt; do
    if [[ -f "$logs/$log" ]]; then tail -15 "$logs/$log"; fi
done
echo "::error::Did not verify a painted Steam sign-in window"
exit 1
