#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
xcrun swiftc -target arm64-apple-macos15.0 -module-cache-path "$PWD/build/modules" \
    Sources/Launcher/{Runtime,CompatibilityInstall,ClientQuit}.swift Sources/Icons/*.swift \
    Sources/Bridge/Bridge.swift Sources/GeneratorCore/AppBinding.swift \
    Sources/Updates/{Release,StandaloneUpdate}.swift Tests/Wine17/CheckSession.swift -o "$tmp/check"
bundle="$tmp/Packager.app/Contents"
mkdir -p "$bundle/Resources"
cp Resources/Info.plist "$bundle/"
cp Engines/Wine17/Config.plist "$bundle/Resources/Settings.plist"
cp Engines/Wine11/Config.plist "$bundle/Resources/Wine11.plist"
cp Engines/Wine10/Config.plist "$bundle/Resources/Wine10.plist"
touch "$bundle/Resources/macfiledlg.dll"
# Without Display.reg a permitted configure stops before launching Wine.
python3 - "$tmp" <<'PY'
import fcntl, os, pathlib, subprocess, sys

root = pathlib.Path(sys.argv[1])
prefix = root / "prefix"
dll = prefix / "drive_c/windows/system32/macfiledlg.dll"
dll.parent.mkdir(parents=True)
info = prefix.stat()
base = pathlib.Path(f"/tmp/.wine-{os.getuid()}")
base.mkdir(mode=0o700, exist_ok=True)
server = base / f"server-{info.st_dev:x}-{info.st_ino:x}"
server.mkdir(mode=0o700)
lock = server / "lock"

def check(engine, action, expected):
    result = subprocess.check_output([root / "check", root / "Packager.app", root, engine, action], text=True)
    assert result.strip() == expected, (engine, action, result)

blocked = "当前登录会话无法连接仍在运行的 Wine 17 服务。请先保存工作，重新启动 Mac 后再打开鹏实 e。"
allowed = "缺少显示设置文件 Display.reg。"
try:
    with lock.open("xb") as writer:
        fcntl.lockf(writer, fcntl.LOCK_EX, 1)
        check("17.0", "configure", blocked)
        check("17.0", "quit", blocked)
        assert not dll.exists() and not (root / "macpicker").is_symlink()
        check("11.0", "configure", allowed)
        check("10.0", "configure", allowed)
    check("17.0", "configure", allowed)
    assert dll.is_file()
finally:
    lock.unlink()
    server.rmdir()
PY
