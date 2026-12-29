#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
build="$PWD/build"
stage=$(mktemp -d "$build/attachment-shell.XXXXXX")
trap 'rm -rf "$stage"' EXIT
export PATH="/opt/homebrew/opt/bison/bin:/opt/homebrew/opt/gettext/bin:/opt/homebrew/bin:$PATH"
export CC=/usr/bin/clang CXX=/usr/bin/clang++ OBJC=/usr/bin/clang MACOSX_DEPLOYMENT_TARGET=15.0
toolchain=llvm-mingw-20261020-ucrt-macos-universal

fetch() {
    local url=$1 checksum=$2 file=$3
    curl -fsSL --retry 2 "$url" -o "$file"
    echo "$checksum  $file" | shasum -a 256 -c -
}

cd "$stage"
fetch "https://github.com/mstorsjo/llvm-mingw/releases/download/20261020/$toolchain.tar.xz" \
    e9c13e4ede38e715003ffc674d4d00a1088df8235439d1f0c16188ff0704c17e llvm.tar.xz
tar -xf llvm.tar.xz
export PATH="$stage/$toolchain/bin:$PATH"

build_shell() (
    local version=$1 revision=$2 checksum=$3
    fetch "https://codeload.github.com/metalsharp/MetalSharp-Wine/tar.gz/$revision" "$checksum" "wine-$version.tar.gz"
    tar -xf "wine-$version.tar.gz"
    cd "MetalSharp-Wine-$revision"
    patch -p0 < "$build/../scripts/attachment-open.patch"
    patch -p0 < "$build/../scripts/client-menu.patch"
    if [[ $version == 10.0 ]]; then
        patch -p0 < "$build/../scripts/display-10.patch"
    fi
    if [[ $version == 17.0 ]]; then
        patch -p0 < "$build/../scripts/camera-17.patch"
    fi
    ./configure --enable-archs=arm64ec,aarch64,i386 --with-mingw=llvm-mingw \
        --without-x --without-wayland --without-freetype --without-gnutls --without-gstreamer \
        --without-ffmpeg --without-sdl --without-vulkan --without-opengl --without-cups \
        --without-gettext --without-gettextpo --without-opencl
    # Wine prefers its bundled implementation for DLLs marked builtin.
    python3 - <<'PY'
from pathlib import Path
makefile = Path("Makefile")
source = makefile.read_text()
flag = "-marm64x -Wl,--wine-builtin -shared dlls/shell32/shell32.spec"
if source.count(flag) != 1:
    raise SystemExit("Unexpected shell32 build rule")
makefile.write_text(source.replace(flag, "-marm64x -shared dlls/shell32/shell32.spec"))
PY
    make -j6 dlls/shell32/aarch64-windows/shell32.dll dlls/winemac.drv/winemac.so
    cp dlls/shell32/aarch64-windows/shell32.dll "$build/shell32-$version.dll"
    cp dlls/winemac.drv/winemac.so "$build/winemac-$version.so"
    if [[ $version == 17.0 ]]; then
        "$build/../scripts/build-wine17.sh"
        "$build/../scripts/build-camera.sh"
    fi
)
build_shell 10.0 54d502e0e87 f28bcaf47b1d6a9abcb535f264645c39c8dcc5b7ebe27625e8e03b5db9e907c5
build_shell 11.0 4baf68bd767 c22660a97756f2da573d0e12491c737e32708c675197e0e437476c950a419c85
build_shell 17.0 dd674e68b19fa02d8c8fdc4d0da47112602b225c aceb9893d5fe565e87b0c803bf614a865641f48105d8663840b1f7e12a672697
