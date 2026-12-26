"""Check that two independently built generator ZIPs carry the same compatibility DLL."""

import hashlib
import io
import sys
import tarfile
import zipfile


def component_hash(path):
    with zipfile.ZipFile(path) as package:
        # Older releases used P11.app as the archive root.
        template_path, = [name for name in package.namelist()
                          if name.endswith(".app/Contents/Resources/ClientTemplate.tar.gz")]
        template = package.read(template_path)
    with tarfile.open(fileobj=io.BytesIO(template), mode="r:gz") as archive:
        component = archive.extractfile("Contents/Resources/PenglabBrowserCompat.dll")
        return hashlib.sha256(component.read()).hexdigest()


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit("Usage: check-compat-rebuild.py first.zip second.zip")
    first, second = map(component_hash, sys.argv[1:])
    if first != second:
        sys.exit(f"Compatibility DLL differs across packages: {first} != {second}")
    print(first)
