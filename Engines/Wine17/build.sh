# Sourced by scripts/build-attachment-shell.sh in a per-engine subshell.
build_shell dd674e68b19fa02d8c8fdc4d0da47112602b225c aceb9893d5fe565e87b0c803bf614a865641f48105d8663840b1f7e12a672697 \
    "$engine/Patches/camera.patch"

patch -s -o libresolv.c dlls/dnsapi/libresolv.c < "$engine/Patches/libresolv.patch"
/usr/bin/clang -std=gnu23 -O2 -fPIC -fvisibility=hidden -fno-strict-aliasing -Wall -Werror \
    -Idlls/dnsapi -Iinclude -D__WINESRC__ -DWINE_UNIX_LIB -c libresolv.c -o libresolv.o
/usr/bin/clang -dynamiclib -install_name @rpath/dnsapi.so -Wl,-rpath,@loader_path/ -o "$build/dnsapi.so" \
    libresolv.o dlls/ntdll/ntdll.so -lresolv

# Use Wine's own end-session dialogs and resources, without replacing wineboot.
patch -s -o shutdown.c programs/wineboot/shutdown.c < "$engine/Patches/shutdown.patch"
make -s programs/wineboot/wineboot.res
arch=aarch64-windows
aarch64-w64-mingw32-clang -c -o shutdown.o shutdown.c -Iprograms/wineboot -Iinclude -Iinclude/msvcrt \
    -D_UCRT -D__WINESRC__ -D__WINE_PE_BUILD -Wall -Werror --no-default-config -fno-strict-aliasing -O2
aarch64-w64-mingw32-clang -c -o ClientExit.o "$engine/ClientExit.c" -Wall -Werror -O2
tools/winegcc/winegcc -o "$build/P11EndSession.exe" --wine-objdir . --cc-cmd="aarch64-w64-mingw32-clang" \
    -b aarch64-w64-mingw32 -mconsole ClientExit.o shutdown.o programs/wineboot/wineboot.res \
    dlls/user32/$arch/libuser32.a libs/winecrt0/$arch/libwinecrt0.a libs/compiler-rt/$arch/libcompiler-rt.a \
    dlls/ucrtbase/$arch/libucrtbase.a dlls/kernel32/$arch/libkernel32.a dlls/ntdll/$arch/libntdll.a -s

"$engine/Camera/build.sh"
