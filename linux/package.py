"""Build a reproducible Python archive containing only WinBridge modules."""

from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

root = Path(__file__).resolve().parents[1]
output = root / "dist" / "WinBridge-linux.pyz"
output.parent.mkdir(exist_ok=True)
entry = b"""import sys
from winbridge.__main__ import main

if len(sys.argv) == 1:
    sys.argv.append("desktop")
raise SystemExit(main())
"""

# Explicit ZipInfo avoids embedding the checkout's modification times.
with output.open("wb") as stream:
    stream.write(b"#!/usr/bin/env python3\n")
    with ZipFile(stream, mode="w") as archive:
        archive.writestr(ZipInfo("__main__.py"), entry, compress_type=ZIP_DEFLATED)
        for module in sorted((root / "winbridge").glob("*.py")):
            archive.writestr(ZipInfo("winbridge/" + module.name), module.read_bytes(),
                             compress_type=ZIP_DEFLATED)
output.chmod(0o755)
print(output)
