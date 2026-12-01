#!/usr/bin/env bash
set -euo pipefail

if [[ $(uname -s) != Darwin || $(uname -m) != arm64 ]]; then
  printf 'Run this smoke test on Apple Silicon macOS.\n' >&2
  exit 1
fi
app=${1:?Provide the location of WinBridge.app.}
runtime="$app/Contents/SharedSupport/Wine"
wine="$runtime/bin/wine"
work=$(mktemp -d "${RUNNER_TEMP:-/tmp}/winbridge-smoke.XXXXXX")
export WINEPREFIX="$work/prefix"
export WINEDLLOVERRIDES="mscoree,mshtml="
export WINEDEBUG=-all
cleanup() {
  "$runtime/bin/wineserver" -k || true
  "$runtime/bin/wineserver" -w || true
  rm -r -- "$work"
}
trap cleanup EXIT

python3 - "$wine" <<'PYTHON'
import os
import subprocess
import sys
import tempfile
import time
from pathlib import Path

wine = sys.argv[1]
server = Path(wine).with_name("wineserver")
assert subprocess.check_output([wine, "--version"], text=True).strip() == "wine-11.0"

def run_command(path, marker, *, verify_rosetta=False):
    start = time.monotonic()
    env = dict(os.environ, WINEDEBUG="-all,+wow") if verify_rosetta else None
    # Background Wine processes can keep pipe writers open until the server
    # goes idle. Capture files let us time the requested command itself.
    with tempfile.TemporaryFile() as stdout, tempfile.TemporaryFile() as stderr:
        subprocess.run([wine, path, "/d", "/c", f"echo {marker}"],
                       check=True, stdout=stdout, stderr=stderr, env=env)
        stdout.seek(0)
        stderr.seek(0)
        output = stdout.read().decode(errors="replace")
        diagnostics = stderr.read().decode(errors="replace")
    assert output.strip() == marker, output
    if verify_rosetta:
        assert "Using the Rosetta 2 WoW64 transition workaround" in diagnostics, diagnostics
    elapsed = time.monotonic() - start
    print(f"{marker} ({elapsed:.2f} s)", flush=True)

run_command(r"C:\windows\system32\cmd.exe", "WINBRIDGE_X64_FRESH_PREFIX")
watcher = subprocess.Popen([server, "-w"])
try:
    time.sleep(6)
    assert watcher.poll() is None, "Wine server exited during the idle launch window"
    run_command(r"C:\windows\system32\cmd.exe", "WINBRIDGE_X64_WARM_PREFIX")
    run_command(r"C:\windows\syswow64\cmd.exe", "WINBRIDGE_X86_WARM_PREFIX", verify_rosetta=True)
finally:
    if watcher.poll() is None:
        watcher.terminate()
    watcher.wait()
PYTHON

name='WinBridge Café Probe.exe'
cp "$WINEPREFIX/drive_c/windows/system32/notepad.exe" "$work/$name"
"$wine" "$work/$name" >"$work/gui.log" 2>&1 &
gui=$!
xcrun swift - "$gui" "$name" <<'SWIFT'
import AppKit
import Foundation

let pid = Int32(CommandLine.arguments[1])!
let expected = CommandLine.arguments[2]
var observed: String?
for _ in 0..<40 {
    if let app = NSRunningApplication(processIdentifier: pid), app.activationPolicy == .regular {
        observed = app.localizedName
        if observed == expected {
            print("Observed registered Windows application name \(expected)")
            exit(0)
        }
    }
    Thread.sleep(forTimeInterval: 0.5)
}
fputs("Expected \(expected) in macOS app registration, saw \(observed ?? "no foreground app")\n", stderr)
exit(1)
SWIFT
