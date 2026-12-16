#!/bin/bash
set -euo pipefail
[[ $(uname -s) = Darwin && $(uname -m) = x86_64 ]]
root="$PWD"
source="$RUNNER_TEMP/wine-11.0"
mkdir -p "$RUNNER_TEMP/build"
tar -xzf wine-11.0-source.tar.gz -C "$RUNNER_TEMP"
cat experiments/dxmt/bridge.c >> "$source/dlls/winemac.drv/window.c"
cat experiments/dxmt/view.m >> "$source/dlls/winemac.drv/cocoa_window.m"
cd "$RUNNER_TEMP/build"
export MACOSX_DEPLOYMENT_TARGET=14.0
export SDKROOT="$(xcrun --sdk macosx --show-sdk-path)"
export CC="$(xcrun --sdk macosx --find clang)"
export BISON="$(brew --prefix bison)/bin/bison"
"$source/configure" --enable-win64 --without-mingw --disable-tests --without-x --without-vulkan
make -j4 dlls/winemac.drv/winemac.so
cp dlls/winemac.drv/winemac.so "$root/"
nm -gU "$root/winemac.so" | grep ' _macdrv_functions$'
otool -L "$root/winemac.so"
