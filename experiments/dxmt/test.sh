#!/bin/bash
# This script operates only on the disposable preview copy extracted by CI.
set -euo pipefail
[[ $(uname -s) = Darwin && $(uname -m) = arm64 && "$PWD" = "$RUNNER_TEMP/dxmt" ]]
export WINEPREFIX="$PWD/test-prefix"
runtime="$PWD/WinBridge.app/Contents/SharedSupport/Wine"
library="$runtime/lib/wine"
curl -fsSL --retry 2 https://github.com/3Shain/dxmt/releases/download/v0.81/dxmt-v0.81.tar.gz -o dxmt.tar.gz
echo '476e59eccd974c3dc74510ea8a9d8d923684414ff1a67c3c76d919cc05eccbe3  dxmt.tar.gz' | shasum -a 256 -c
tar -xzf dxmt.tar.gz v0.81/x86_64-unix v0.81/x86_64-windows
cp winemac.so v0.81/x86_64-unix/winemetal.so "$library/x86_64-unix/"
cp v0.81/x86_64-windows/{winemetal,dxgi,d3d11,d3d10core}.dll "$library/x86_64-windows/"
for module in winemac winemetal; do
    codesign --force --sign - "$library/x86_64-unix/$module.so"
done
export WINEDLLOVERRIDES='mscoree,mshtml='
export WINEDEBUG='fixme-all,+loaddll'
trap '"$runtime/bin/wineserver" -k || true' EXIT
status=0
"$runtime/bin/wine" "$PWD/d3d11.exe" >dxmt.log 2>&1 || status=$?
grep -iE 'dxmt|metal|d3d11|dxgi|err:' dxmt.log | tail -50 || true
tail -12 dxmt.log
test "$status" = 0
grep -i 'winemetal.dll' dxmt.log
grep -F 'D3D11_OK' dxmt.log
