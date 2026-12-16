"""Start the Windows Steam installer or client through a supplied Wine engine."""

import subprocess
from pathlib import Path

from typing import IO

from .launch import start_windows, wait_for_exit


def steam_app_id(value: str) -> str:
    if not 1 <= len(value) <= 10 or not value.isascii() or not value.isdecimal():
        raise ValueError("Steam App ID must be a positive 32-bit decimal integer")
    number = int(value)
    if not 1 <= number <= 0xFFFFFFFF:
        raise ValueError("Steam App ID must be a positive 32-bit decimal integer")
    return str(number)


def start_steam(
    wine: Path, prefix: Path, executable: Path, *,
    installing: bool = False, app_id: str | None = None, metal_hud: bool = False,
    software_rendering: bool = False, wineserver: Path | None = None,
    log: IO[bytes] | None = None, silent_install: bool = False,
) -> subprocess.Popen:
    arguments = []
    if installing:
        if app_id is not None:
            raise ValueError("Steam setup does not take a game App ID")
        if silent_install:
            arguments.append("/S")
    else:
        if software_rendering:
            arguments.extend(["-cef-disable-gpu", "-cef-disable-gpu-compositing"])
        if app_id is not None:
            arguments.extend(["-applaunch", steam_app_id(app_id)])
    return start_windows(
        wine, prefix, executable, tuple(arguments), allow_new=installing,
        metal_hud=metal_hud, wineserver=wineserver, log=log,
    )


def run_steam(wine: Path, prefix: Path, executable: Path, **options) -> int:
    return wait_for_exit(start_steam(wine, prefix, executable, **options))


def find_steam(prefix: Path) -> Path | None:
    for folder in ("Program Files (x86)", "Program Files"):
        path = prefix.expanduser() / "drive_c" / folder / "Steam" / "Steam.exe"
        if path.is_file():
            return path
    return None
