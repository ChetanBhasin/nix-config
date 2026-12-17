#!/usr/bin/env python3
"""Manage the Ironbar macOS-style Downloads fan popover.

Usage: niri-downloads-fan {refresh|toggle|open <index>|open-dir|close}
"""

from __future__ import annotations

import html
import json
import os
from pathlib import Path
import socket
import stat
import subprocess
import sys
import time

MAX_ITEMS = 8
MAX_THUMB_BYTES = 10 * 1024 * 1024
BAR_NAME = "dock"
WIDGET_NAME = "dock-downloads"
DEFAULT_ICON = "icon:text-x-generic"

IMAGE_EXTS = {
    ".bmp",
    ".gif",
    ".ico",
    ".jpeg",
    ".jpg",
    ".png",
    ".svg",
    ".webp",
}

EXT_ICONS = {
    ".7z": "icon:application-zip",
    ".aac": "icon:audio-x-generic",
    ".appimage": "icon:application-x-executable",
    ".avi": "icon:video-x-generic",
    ".bash": "icon:text-x-script",
    ".bin": "icon:application-x-executable",
    ".bz2": "icon:application-x-compressed-tar",
    ".c": "icon:text-x-script",
    ".cfg": "icon:text-x-generic",
    ".conf": "icon:text-x-generic",
    ".cpp": "icon:text-x-script",
    ".css": "icon:text-x-script",
    ".csv": "icon:x-office-spreadsheet",
    ".deb": "icon:application-x-executable",
    ".diff": "icon:text-x-generic",
    ".doc": "icon:x-office-document",
    ".docx": "icon:x-office-document",
    ".exe": "icon:application-x-executable",
    ".flac": "icon:audio-x-generic",
    ".go": "icon:text-x-script",
    ".gz": "icon:application-x-compressed-tar",
    ".h": "icon:text-x-script",
    ".html": "icon:text-x-script",
    ".ini": "icon:text-x-generic",
    ".js": "icon:text-x-script",
    ".json": "icon:application-json",
    ".log": "icon:text-x-generic",
    ".m4a": "icon:audio-x-generic",
    ".md": "icon:text-x-generic",
    ".mkv": "icon:video-x-generic",
    ".mov": "icon:video-x-generic",
    ".mp3": "icon:audio-x-generic",
    ".mp4": "icon:video-x-generic",
    ".nix": "icon:text-x-script",
    ".odp": "icon:x-office-presentation",
    ".ods": "icon:x-office-spreadsheet",
    ".odt": "icon:x-office-document",
    ".ogg": "icon:audio-x-generic",
    ".opus": "icon:audio-x-generic",
    ".patch": "icon:text-x-generic",
    ".pdf": "icon:application-pdf",
    ".ppt": "icon:x-office-presentation",
    ".pptx": "icon:x-office-presentation",
    ".py": "icon:text-x-script",
    ".rar": "icon:application-zip",
    ".rpm": "icon:application-x-executable",
    ".rs": "icon:text-x-script",
    ".rtf": "icon:x-office-document",
    ".sh": "icon:text-x-script",
    ".tar": "icon:application-x-compressed-tar",
    ".tgz": "icon:application-x-compressed-tar",
    ".toml": "icon:text-x-script",
    ".ts": "icon:text-x-script",
    ".txt": "icon:text-x-generic",
    ".wav": "icon:audio-x-generic",
    ".webm": "icon:video-x-generic",
    ".xls": "icon:x-office-spreadsheet",
    ".xlsx": "icon:x-office-spreadsheet",
    ".xml": "icon:text-x-script",
    ".xz": "icon:application-x-compressed-tar",
    ".yaml": "icon:text-x-script",
    ".yml": "icon:text-x-script",
    ".zip": "icon:application-zip",
    ".zsh": "icon:text-x-script",
    ".zst": "icon:application-x-compressed-tar",
}


def downloads_dir() -> Path:
    return Path(os.environ.get("DOWNLOADS_DIR", str(Path.home() / "Downloads")))


def runtime_dir() -> Path:
    return Path(os.environ.get("XDG_RUNTIME_DIR", "/tmp"))


def sock_path() -> Path:
    return runtime_dir() / "ironbar-ipc.sock"


def state_path() -> Path:
    return runtime_dir() / "niri-downloads-fan.json"


def ipc(payload: dict) -> dict | None:
    path = sock_path()
    if not path.exists():
        return None
    data = (json.dumps(payload, separators=(",", ":")) + "\n").encode("utf-8")
    try:
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as conn:
            conn.settimeout(1.0)
            conn.connect(str(path))
            conn.sendall(data)
            chunks: list[bytes] = []
            while True:
                chunk = conn.recv(4096)
                if not chunk:
                    break
                chunks.append(chunk)
                if b"\n" in chunk:
                    break
        if not chunks:
            return None
        return json.loads(b"".join(chunks).decode("utf-8"))
    except (OSError, json.JSONDecodeError):
        return None


def sock_signature() -> list[int] | None:
    try:
        st = sock_path().stat()
    except OSError:
        return None
    return [st.st_ino, st.st_mtime_ns]


def load_state() -> dict:
    try:
        return json.loads(state_path().read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return {}


def save_state(state: dict) -> None:
    target = state_path()
    tmp = target.with_name(f".{target.name}.{os.getpid()}.tmp")
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            json.dump(state, handle)
        os.replace(tmp, target)
    except BaseException:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        raise


def safe_label(name: str) -> str:
    cleaned = name.replace("\r", " ").replace("\n", " ")
    # Ironbar treats strings containing "<span" as raw Pango markup.
    if "<span" in cleaned:
        return f"<span>{html.escape(cleaned)}</span>"
    return cleaned


def icon_for(path: Path, st: os.stat_result) -> str:
    if stat.S_ISDIR(st.st_mode):
        return "icon:folder"
    ext = path.suffix.lower()
    raw = str(path)
    if ext in IMAGE_EXTS:
        if stat.S_ISREG(st.st_mode) and st.st_size <= MAX_THUMB_BYTES and "\n" not in raw:
            # Ironbar reads local file:// paths without URL-decoding.
            return f"file://{raw}"
        return "icon:image-x-generic"
    if ext in EXT_ICONS:
        return EXT_ICONS[ext]
    if st.st_mode & stat.S_IXUSR:
        return "icon:application-x-executable"
    return "icon:application-octet-stream"


def list_entries(directory: Path) -> list[tuple[float, Path, os.stat_result]]:
    if not directory.is_dir():
        return []
    entries: list[tuple[float, Path, os.stat_result]] = []
    try:
        with os.scandir(directory) as it:
            for item in it:
                if item.name.startswith("."):
                    continue
                try:
                    st = item.stat(follow_symlinks=True)
                except OSError:
                    try:
                        st = item.stat(follow_symlinks=False)
                    except OSError:
                        continue
                entries.append((st.st_mtime, Path(item.path), st))
    except OSError:
        return []
    entries.sort(key=lambda row: row[0], reverse=True)
    return entries


def refresh() -> bool:
    directory = downloads_dir()
    entries = list_entries(directory)
    total = len(entries)
    visible = entries[:MAX_ITEMS]
    shown = len(visible)

    new_vars: dict[str, str] = {
        "dl_empty": "1" if shown == 0 else "0",
        "dl_more_label": (
            f"{total - shown} more in Files" if total > shown else "Open in Files"
        ),
    }
    paths: list[str] = []
    for i in range(MAX_ITEMS):
        if i < shown:
            _, path, st = visible[i]
            paths.append(str(path))
            new_vars[f"dl_show_{i}"] = "1"
            new_vars[f"dl_name_{i}"] = safe_label(path.name)
            new_vars[f"dl_icon_{i}"] = icon_for(path, st)
        else:
            new_vars[f"dl_show_{i}"] = "0"
            new_vars[f"dl_name_{i}"] = ""
            new_vars[f"dl_icon_{i}"] = DEFAULT_ICON

    sig = sock_signature()
    prev = load_state()
    same_server = sig is not None and prev.get("sock") == sig
    prev_vars: dict[str, str] = prev.get("vars", {}) if same_server else {}
    prev_count = prev.get("count") if same_server else None

    changed = False
    for key, value in new_vars.items():
        if prev_vars.get(key) != value:
            ipc({"command": "var", "subcommand": "set", "key": key, "value": value})
            changed = True

    if prev_count != shown:
        for n in range(MAX_ITEMS + 1):
            if n != shown and (prev_count is None or n == prev_count):
                ipc(
                    {
                        "command": "style",
                        "subcommand": "remove_class",
                        "module_name": WIDGET_NAME,
                        "name": f"dl-count-{n}",
                    }
                )
        ipc(
            {
                "command": "style",
                "subcommand": "add_class",
                "module_name": WIDGET_NAME,
                "name": f"dl-count-{shown}",
            }
        )
        changed = True

    save_state({"sock": sig, "paths": paths, "vars": new_vars, "count": shown})
    return changed


def hide_popup() -> None:
    ipc({"command": "bar", "name": BAR_NAME, "subcommand": "hide_popup"})


def spawn_detached(argv: list[str]) -> None:
    subprocess.Popen(
        argv,
        stdin=subprocess.DEVNULL,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        start_new_session=True,
    )


def toggle() -> None:
    res = ipc({"command": "bar", "name": BAR_NAME, "subcommand": "get_popup_visible"})
    if res and res.get("type") == "ok_value" and res.get("value") == "true":
        hide_popup()
        return
    if refresh():
        # Let Ironbar apply ironvar GLib updates before GTK measures the popover.
        time.sleep(0.02)
    ipc(
        {
            "command": "bar",
            "name": BAR_NAME,
            "subcommand": "show_popup",
            "widget_name": WIDGET_NAME,
        }
    )


def open_slot(raw_index: str) -> None:
    try:
        index = int(raw_index)
    except ValueError:
        return
    paths = load_state().get("paths", [])
    if not (0 <= index < len(paths)):
        hide_popup()
        return
    target = Path(paths[index])
    hide_popup()
    if not target.exists():
        return
    if target.is_dir():
        spawn_detached(["nautilus", str(target)])
    else:
        spawn_detached(["xdg-open", str(target)])


def open_dir() -> None:
    hide_popup()
    spawn_detached(["nautilus", str(downloads_dir())])


def main(argv: list[str]) -> int:
    if len(argv) < 2:
        return 64
    cmd = argv[1]
    if cmd == "refresh":
        refresh()
    elif cmd == "toggle":
        toggle()
    elif cmd == "open" and len(argv) == 3:
        open_slot(argv[2])
    elif cmd == "open-dir":
        open_dir()
    elif cmd == "close":
        hide_popup()
    else:
        return 64
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
