#!/bin/bash
# Run in the configured, patched MetalSharp Wine 17 tree.
set -euo pipefail
adapter=$(cd "$(dirname "$0")" && pwd)
project=$(cd "$adapter/../../.." && pwd)
src="$project/Engines/Shared/Camera"
out="$project/build/camera-17"
make -j6 dlls/qcap/{aarch64,i386}-windows/qcap.dll
mkdir -p "$out"/{aarch64-unix,aarch64-windows,i386-windows}
for arch in aarch64-windows i386-windows; do
    cp "dlls/qcap/$arch/qcap.dll" "$out/$arch/"
done

# Keep Wine's WOW64 conversions and native call tables paired with both PE modules.
sed -n '/^const unixlib_entry_t __wine_unix_call_funcs\[\]/,/^#endif \/\* _WIN64 \*\//p' \
    dlls/qcap/v4l.c > dlls/qcap/qcap_calls.inc
cc=(/usr/bin/clang -arch arm64 -O2 -Wall -Werror)
"${cc[@]}" -D_WIN64 -D__WINESRC__ -DWINE_UNIX_LIB -Iinclude -Idlls/qcap -I"$src" \
    -c "$adapter/qcap.c" -o dlls/qcap/p11.o
"${cc[@]}" -fobjc-arc -dynamiclib -framework Foundation -framework AVFoundation \
    -Wl,-install_name,@rpath/avicap32.so "$adapter/avicap32.m" -o "$out/aarch64-unix/avicap32.so"
"${cc[@]}" -dynamiclib -Wl,-install_name,@rpath/qcap.so \
    "$src/Client.c" dlls/qcap/p11.o -o "$out/aarch64-unix/qcap.so"
"${cc[@]}" -fobjc-arc -framework Foundation -framework AVFoundation \
    -framework CoreMedia -framework CoreVideo -framework Accelerate \
    "$src/Camera.m" "$src/Helper.m" -o "$out/aarch64-unix/P11Camera"
cp "$src/COPYING.LIB" "$out/"
