#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
engine="${1:?Supply the absolute path to MetalSharp-Wine.app}"
tmp=$(mktemp -d)
bundle="$tmp/Client.app/Contents"
res="$bundle/Resources"
mkdir -p "$bundle/MacOS" "$bundle/Helpers" "$res/Engine"
cp Resources/Info.plist "$bundle/"
plutil -replace CFBundleIdentifier -string org.p11.client.portable.wine17 "$bundle/Info.plist"
cp Engines/Wine17/Config.plist "$res/Settings.plist"
ln -s "$engine" "$res/Engine/MetalSharp-Wine.app"
ln -s "$engine/Contents/lib/wine/aarch64-unix/wine" "$bundle/MacOS/wine"
xcrun clang -arch arm64 -mmacosx-version-min=26.0 -Os -Wall -Wextra -Werror \
    Engines/Wine17/Wine4K.c -o "$bundle/Helpers/Wine4K"
x86_64-w64-mingw32-gcc -Os -Wall -Werror -municode Engines/Shared/Display/Window.c -o "$res/Window.exe"
x86_64-w64-mingw32-gcc -Os -Wall -Werror -shared Engines/Shared/Display/WindowQuit.c -o "$res/WindowQuit.dll"
xcrun swiftc -target arm64-apple-macos15.0 -module-cache-path "$PWD/build/modules" \
    Sources/Launcher/{Runtime,CompatibilityInstall,ClientQuit}.swift Sources/Icons/*.swift \
    Sources/Bridge/Bridge.swift Sources/GeneratorCore/AppBinding.swift \
    Sources/Updates/{Release,StandaloneUpdate}.swift Tests/Wine17/CheckWatcher.swift -o "$tmp/check"
cd "$tmp"
export HOME="$tmp/home" WINEPREFIX="$tmp/prefix" WINEDEBUG=-all WINEDLLOVERRIDES="mscoree,mshtml="
mkdir "$HOME" "$WINEPREFIX"
cat > "$WINEPREFIX/user.reg" <<'REG'
WINE REGISTRY Version 2

[Software\\Wine\\Drivers]
"Graphics"="null"
REG
bin="$engine/Contents/MacOS"
"$bin/wine" wineboot -i
python3 - "$tmp/Client.app" "$bin/wineserver" <<'PY'
import contextlib, select, subprocess, sys

launcher = subprocess.Popen(["./check", sys.argv[1]], stdin=subprocess.PIPE, stdout=subprocess.PIPE)
with contextlib.closing(select.kqueue()) as queue:
    pid = int(launcher.stdout.readline())
    # macOS sys/event.h defines NOTE_EXITSTATUS, which Python's select omits.
    exit_status = 0x04000000
    watch = select.kevent(pid, filter=select.KQ_FILTER_PROC, flags=select.KQ_EV_ADD,
                          fflags=select.KQ_NOTE_EXIT | exit_status)
    assert not queue.control([watch], 1, 0.5), "watcher exited while launcher was alive"
    launcher.stdin.close()
    assert launcher.wait(timeout=5) == 0
    events = queue.control([], 1, 5)
    assert events, "watcher survived launcher exit"
    assert events[0].fflags & exit_status and events[0].data == 0, events[0]
server = subprocess.Popen([sys.argv[2], "-w"])
assert server.wait(timeout=30) == 0
print("PASS Wine 17 watcher and server exited without a shutdown request")
PY
cd /
rm -rf "$tmp"
