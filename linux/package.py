"""Build an executable zipapp containing only WinBridge's Python modules."""

import shutil
import tempfile
import zipapp
from pathlib import Path

root = Path(__file__).resolve().parents[1]
output = root / "dist" / "WinBridge-linux.pyz"
output.parent.mkdir(exist_ok=True)
with tempfile.TemporaryDirectory() as directory:
    app = Path(directory)
    (app / "winbridge").mkdir()
    for module in (root / "winbridge").glob("*.py"):
        shutil.copyfile(module, app / "winbridge" / module.name)
    (app / "__main__.py").write_text(
        'import sys\nfrom winbridge.__main__ import main\n'
        'if len(sys.argv) == 1: sys.argv.append("desktop")\n'
        'raise SystemExit(main())\n'
    )
    zipapp.create_archive(app, output, interpreter="/usr/bin/env python3", compressed=True)
print(output)
