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
# Use the same Windows cross-compiler as the preview build.
toolchain=llvm-mingw-20260616-ucrt-macos-universal
curl -fsSL --retry 3 "https://github.com/mstorsjo/llvm-mingw/releases/download/20260616/$toolchain.tar.xz" -o compiler.tar.xz
echo '2cab02a2e964bd4aae981150a45985d07c657cfa8d244959eb9e2dcc5eedd7b1  compiler.tar.xz' | shasum -a 256 -c
tar -xf compiler.tar.xz
export PATH="$(dirname "$BISON"):$(dirname "$CC"):$PATH:$PWD/$toolchain/bin"
"$source/configure" --enable-archs=i386,x86_64 --with-mingw="$PWD/$toolchain/bin/clang" \
    --disable-tests --without-x --without-vulkan
make -j4 dlls/winemac.drv/winemac.so
cp dlls/winemac.drv/winemac.so "$root/"
nm -gU "$root/winemac.so" | grep ' _macdrv_functions$'
otool -L "$root/winemac.so"
