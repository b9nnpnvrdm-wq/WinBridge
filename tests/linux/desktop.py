"""Exercise the packaged GUI's Run EXE action against the Windows timer."""

import os
import sys
import time
import tkinter as tk
from pathlib import Path

sys.path.insert(0, str(Path("dist/WinBridge-linux.pyz").absolute()))
from winbridge.desktop import Desktop

root = tk.Tk()
app = Desktop(root)
app.wine.set(sys.argv[1])
app.apps_prefix.set(sys.argv[2])
app.program.set(str(Path("dist/timer.exe").resolve()))
root.update()
app.open_app.invoke()
deadline = time.monotonic() + 90
while app.active and time.monotonic() < deadline:
    root.update()
    time.sleep(0.05)
if app.active or "status 0." not in app.status.get():
    raise RuntimeError(app.status.get())
app.show_log.invoke()
root.update()
if "WINBRIDGE_TIMER_OK" not in app.log.read_text(errors="replace"):
    raise RuntimeError("Missing timer output in desktop log")
print("Desktop launched the timer, observed exit 0 and opened its log.")
root.destroy()
