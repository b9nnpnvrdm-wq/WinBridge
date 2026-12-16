"""Small Linux desktop using the same process and prefix checks as the CLI."""

import os
import shutil
import subprocess
import tempfile
from pathlib import Path

from .launch import start_windows
from .steam import find_steam, start_steam


def data_home() -> Path:
    base = Path(os.environ.get("XDG_DATA_HOME", ""))
    if not base.is_absolute():
        base = Path.home() / ".local/share"
    return base / "winbridge"


class Desktop:
    def __init__(self, root):
        import tkinter as tk
        from tkinter import ttk

        self.root = root
        root.title("WinBridge for Linux")
        root.minsize(680, 460)
        root.columnconfigure(0, weight=1)
        root.rowconfigure(0, weight=1)
        panel = ttk.Frame(root, padding=22)
        panel.grid(sticky="nsew")
        panel.columnconfigure(0, weight=1)
        panel.rowconfigure(1, weight=1)
        ttk.Label(panel, text="WinBridge", font=("Sans", 20, "bold")).grid(sticky="w", pady=(0, 12))
        tabs = ttk.Notebook(panel)
        tabs.grid(sticky="nsew")
        apps, steam, engine = [ttk.Frame(tabs, padding=18) for _ in range(3)]
        for tab, title in zip((apps, steam, engine), ("Windows Apps", "Steam", "Engine")):
            tab.columnconfigure(1, weight=1)
            tabs.add(tab, text=title)

        def field(frame, row, title, value="", directory=False):
            var = tk.StringVar(value=str(value))
            ttk.Label(frame, text=title).grid(row=row, column=0, sticky="w", pady=6)
            ttk.Entry(frame, textvariable=var).grid(row=row, column=1, sticky="ew", padx=10)
            ttk.Button(frame, text="Browse…", command=lambda: self.browse(var, directory)).grid(row=row, column=2)
            return var

        def note(frame, row, text):
            ttk.Label(frame, text=text, wraplength=555, justify="left").grid(
                row=row, column=0, columnspan=3, sticky="w", pady=10)

        note(apps, 0, "Choose a trusted Windows program or installer. Use a new environment for each app.")
        self.apps_prefix = field(apps, 1, "Environment", data_home() / "Apps", True)
        self.program = field(apps, 2, "Windows EXE")
        self.open_app = ttk.Button(apps, text="Run EXE", command=lambda: self.launch("app"))
        self.open_app.grid(row=3, column=2, pady=10)
        note(apps, 4, "Wine can access your Linux files. Separate environments keep settings apart but do not sandbox programs.")

        self.steam_prefix = field(steam, 0, "Environment", data_home() / "Steam", True)
        self.setup = field(steam, 1, "SteamSetup.exe")
        ttk.Button(steam, text="Install Steam", command=lambda: self.launch("install")).grid(row=2, column=2, pady=6)
        self.client = field(steam, 3, "Steam.exe")
        self.steam_prefix.trace_add("write", lambda *_: self.client.set(""))
        self.game = tk.StringVar()
        ttk.Label(steam, text="Game App ID").grid(row=4, column=0, sticky="w")
        ttk.Entry(steam, textvariable=self.game).grid(row=4, column=1, sticky="ew", padx=10)
        self.software = tk.BooleanVar(value=False)
        ttk.Checkbutton(steam, text="Software rendering for the Steam interface", variable=self.software).grid(
            row=5, column=0, columnspan=2, sticky="w", pady=10)
        ttk.Button(steam, text="Start Steam / game", command=lambda: self.launch("steam")).grid(row=5, column=2)
        note(steam, 6, "Get SteamSetup.exe from Valve. Leave Steam.exe blank to detect a standard installation. Leave the App ID blank to open Steam.")

        loader = shutil.which("wine") or shutil.which("wine64")
        server = shutil.which("wineserver")
        self.wine = field(engine, 0, "Wine loader", loader or "")
        self.server = field(engine, 1, "Wine server", server or "")
        self.warm = tk.BooleanVar(value=bool(loader and server and Path(loader).parent == Path(server).parent))
        for var in (self.wine, self.server):
            var.trace_add("write", lambda *_: self.warm.set(False))
        ttk.Checkbutton(engine, text="Keep Wine warm for 45 seconds between launches", variable=self.warm).grid(
            row=2, column=0, columnspan=3, sticky="w", pady=12)
        note(engine, 3, "Use trusted executables from the same Wine installation. Warm launches apply to existing environments when starting a new Wine server. Changes apply for this session.")
        self.status = tk.StringVar(value="Ready." if loader else "Choose a Wine loader in Engine.")
        self.log = None
        self.active = {}
        footer = ttk.Frame(panel)
        footer.grid(sticky="ew", pady=(12, 0))
        footer.columnconfigure(0, weight=1)
        ttk.Label(footer, textvariable=self.status, wraplength=495).grid(row=0, column=0, sticky="w")
        self.show_log = ttk.Button(footer, text="View log", command=self.view_log, state="disabled")
        self.show_log.grid(row=0, column=1, padx=(8, 0))

    def view_log(self):
        import tkinter as tk
        from tkinter.scrolledtext import ScrolledText
        try:
            with self.log.open("rb") as stream:
                stream.seek(max(0, self.log.stat().st_size - 65536))
                tail = stream.read(65536).decode(errors="replace")
        except OSError as error:
            self.status.set(str(error))
            return
        window = tk.Toplevel(self.root)
        window.title(f"WinBridge | {self.log.name} | Last 64 KiB")
        body = ScrolledText(window, width=94, height=28)
        body.pack(fill="both", expand=True)
        body.insert("end", tail or "No output yet.")
        body.see("end")
        body.configure(state="disabled")

    @staticmethod
    def browse(var, directory):
        from tkinter import filedialog
        value = filedialog.askdirectory() if directory else filedialog.askopenfilename()
        if value:
            var.set(value)

    def launch(self, mode):
        try:
            location = (self.apps_prefix if mode == "app" else self.steam_prefix).get()
            if not location or not Path(location).expanduser().is_absolute():
                raise ValueError("Choose an absolute environment path.")
            prefix = Path(location).expanduser().resolve()
            game = self.game.get().strip() if mode == "steam" else ""
            key = (prefix, "game" if game else mode)
            running = {kind for path, kind in self.active if path == prefix}
            if running and not (game and running == {"steam"}):
                raise ValueError("A command is already running in this environment.")
            wine = Path(self.wine.get())
            server = Path(self.server.get()) if self.warm.get() else None
            if mode == "steam":
                program = self.client.get() or find_steam(prefix)
            else:
                program = (self.program if mode == "app" else self.setup).get()
            if not program:
                raise ValueError("Select the Windows executable first.")
            logs = data_home() / "Logs"
            logs.mkdir(parents=True, exist_ok=True, mode=0o700)
            with tempfile.NamedTemporaryFile(dir=logs, suffix=".log", delete=False) as log:
                self.log = Path(log.name)
                self.show_log.configure(state="normal")
                if mode == "app":
                    child = start_windows(wine, prefix, Path(program), wineserver=server, log=log)
                else:
                    child = start_steam(
                        wine, prefix, Path(program), installing=mode == "install", app_id=game or None,
                        software_rendering=self.software.get(), wineserver=server, log=log,
                    )
            self.active[key] = child
            name = Path(program).name
            self.status.set(f"Starting {name}…")
            self.poll(key, name, self.log)
        except (ValueError, OSError, subprocess.TimeoutExpired) as error:
            self.status.set(str(error))

    def poll(self, key, name, log):
        code = self.active[key].poll()
        if code is None:
            self.root.after(300, self.poll, key, name, log)
            return
        del self.active[key]
        self.log = log
        self.status.set(f"{name} command exited with status {code}. Child processes may still be open.")


def desktop() -> int:
    try:
        import tkinter as tk
    except ImportError as error:
        raise ValueError("Install Python Tk support (python3-tk on Debian/Ubuntu).") from error
    try:
        root = tk.Tk()
    except tk.TclError as error:
        raise ValueError(f"Cannot open the Linux desktop. {error}") from error
    Desktop(root)
    root.mainloop()
    return 0
