"""Shared launcher for the Python desktop and command-line tools."""

import os
import subprocess
from pathlib import Path
from typing import IO

from .pe import inspect_pe


def initialized(prefix: Path) -> bool:
    drive = prefix / "drive_c"
    if not drive.is_dir():
        return False
    # Wine can defer writing system.reg until its server exits.
    return (prefix / "system.reg").is_file() or (
        (prefix / "dosdevices/c:").resolve() == drive.resolve()
        and (drive / "windows/system32/ntdll.dll").is_file()
    )


def start_windows(
    wine: Path, prefix: Path, executable: Path, arguments: tuple[str, ...] = (),
    *, allow_new: bool = True, metal_hud: bool = False,
    wineserver: Path | None = None, log: IO[bytes] | None = None,
) -> subprocess.Popen:
    wine = wine.expanduser().absolute()
    executable = executable.expanduser().resolve()
    prefix = prefix.expanduser().resolve()
    image = inspect_pe(executable)
    if image.dll or image.machine not in {"x86", "x86-64"}:
        raise ValueError("expected a Windows x86 or x86-64 executable")
    if prefix.exists() and not prefix.is_dir():
        raise ValueError("Wine prefix path must be a directory")
    ready = initialized(prefix)
    if not ready:
        if not allow_new:
            raise ValueError("Wine prefix is not initialized. Run steam-install first.")
        if prefix.exists() and any(prefix.iterdir()):
            raise ValueError("choose a new, empty, or initialized Wine prefix")
    if not wine.is_file() or not os.access(wine, os.X_OK):
        raise ValueError("Choose an executable Wine loader.")
    env = dict(os.environ, WINEPREFIX=str(prefix))
    env.setdefault("WINEDEBUG", "fixme-all")
    if metal_hud:
        env["MTL_HUD_ENABLED"] = "1"
    if wineserver is not None:
        server = wineserver.expanduser().absolute()
        if not server.is_file() or not os.access(server, os.X_OK):
            raise ValueError("Choose the matching wineserver or turn off warm launches.")
        env["WINESERVER"] = str(server)
        if ready:
            # The idle timeout must be set when starting the server. A running
            # server returns 2 and retains its current timeout. Never kill it.
            result = subprocess.run(
                [str(server), "-p45"], env=env, timeout=5,
                stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=log,
            )
            if result.returncode not in (0, 2):
                raise ValueError(f"wineserver failed with status {result.returncode}. Check the Wine pair.")
    prefix.parent.mkdir(parents=True, exist_ok=True)
    return subprocess.Popen(
        [str(wine), str(executable), *arguments], cwd=executable.parent,
        env=env, stdout=log, stderr=log,
    )


def wait_for_exit(child: subprocess.Popen) -> int:
    code = child.wait()
    if code < 0:
        raise ValueError(f"Wine process terminated by signal {-code}")
    return code
