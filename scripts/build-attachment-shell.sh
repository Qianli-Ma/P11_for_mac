#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
engines="$PWD/Engines"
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

# Leave the configured Wine tree as the working directory for the engine's helpers.
build_shell() {
    local revision=$1 checksum=$2 patch_file
    shift 2
    fetch "https://codeload.github.com/metalsharp/MetalSharp-Wine/tar.gz/$revision" "$checksum" "wine-$version.tar.gz"
    tar -xf "wine-$version.tar.gz"
    cd "MetalSharp-Wine-$revision"
    patch -p0 < "$engines/Shared/Attachments/attachment-open.patch"
    patch -p0 < "$engines/Shared/Menu/client-menu.patch"
    for patch_file in "$@"; do
        patch -p0 < "$patch_file"
    done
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
}

for version in 10.0 11.0 17.0; do
    engine="$engines/Wine${version%%.*}"
    (source "$engine/build.sh")
done
