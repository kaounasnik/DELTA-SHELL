#!/usr/bin/env python3
"""
Reticle Shell — Zero-Idle-CPU Linux Download Watcher (Phase 4, Batch 6)

Pure Python 3 stdlib implementation:
- Blocking Linux inotify (libc.inotify_init1) via select() -> 0% CPU when idle.
- Background dbus-monitor listener for com.canonical.Unity.LauncherEntry Update signals
  (exact live progress from Firefox, LibreWolf, Mullvad Browser, Chromium, Brave, etc.).
- Binary .aria2 control file parser for exact totalLength & progress.
- Tracks both temp-suffix downloads (.part, .crdownload, .download, .opdownload, .aria2,
  .ytdl, .tmp) and direct growing files (curl -o / wget).
- Interactive newline-delimited JSON commands on stdin for safe download abort.
"""

import ctypes
import ctypes.util
import errno
import json
import os
import re
import select
import shutil
import signal
import struct
import subprocess
import sys
import threading
import time
from collections import deque
from pathlib import Path
from typing import Dict, List, Optional, Set, Tuple

# Linux inotify constants (x86_64 / aarch64 Linux)
IN_NONBLOCK = 0x00000800
IN_CLOEXEC = 0x00080000

IN_CLOSE_WRITE = 0x00000008
IN_MOVED_FROM = 0x00000040
IN_MOVED_TO = 0x00000080
IN_CREATE = 0x00000100
IN_DELETE = 0x00000200
IN_DELETE_SELF = 0x00000400
IN_MOVE_SELF = 0x00000800
IN_Q_OVERFLOW = 0x00004000
IN_ISDIR = 0x40000000

WATCH_MASK = (
    IN_CREATE
    | IN_MOVED_TO
    | IN_MOVED_FROM
    | IN_DELETE
    | IN_CLOSE_WRITE
)

INOTIFY_HEADER_FMT = "iIII"
INOTIFY_HEADER_SIZE = struct.calcsize(INOTIFY_HEADER_FMT)

TEMP_SUFFIXES = (
    ".part",
    ".crdownload",
    ".download",
    ".opdownload",
    ".aria2",
    ".ytdl",
    ".tmp",
)

BROWSER_SUFFIXES = (
    ".part",
    ".crdownload",
    ".download",
    ".opdownload",
)

CLI_OWNER_NAMES = (
    "curl",
    "wget",
    "wget2",
    "yt-dlp",
    "aria2c",
    "axel",
    "rsync",
)

BROWSER_OWNER_NAMES = (
    "firefox",
    "librewolf",
    "mullvad",
    "chromium",
    "chrome",
    "brave",
    "vivaldi",
    "zen",
    "floorp",
    "opera",
)

LONG_EXT_MAP = {
    "APPIMAGE": "APP",
    "TORRENT": "TOR",
    "DESKTOP": "APP",
    "MARKDOWN": "MD",
    "PYTHON": "PY",
    "JAVASCRIPT": "JS",
    "TYPESCRIPT": "TS",
    "KOTLIN": "KT",
}

ACTIVE_TICK_SECONDS = 0.35
CANDIDATE_MAX_IDLE_SECONDS = 1.6
DIRECT_STAGNANT_SECONDS = 3.2
LAUNCHER_STALE_SECONDS = 12.0
OWNER_REFRESH_SECONDS = 2.5


def resolve_download_dir() -> str:
    """Resolve user's XDG Downloads directory with fallback to ~/Downloads."""
    if shutil.which("xdg-user-dir"):
        try:
            res = subprocess.run(
                ["xdg-user-dir", "DOWNLOAD"],
                capture_output=True,
                text=True,
                timeout=2.0,
                check=False,
            )
            out = (res.stdout or "").strip()
            if out and os.path.isdir(out):
                return os.path.realpath(out)
        except Exception:
            pass
    fallback = os.path.join(os.path.expanduser("~"), "Downloads")
    os.makedirs(fallback, exist_ok=True)
    return os.path.realpath(fallback)


def has_temp_suffix(name: str) -> bool:
    low = name.lower()
    return any(low.endswith(suf) for suf in TEMP_SUFFIXES)


def strip_temp_suffixes(name: str) -> str:
    clean = name
    changed = True
    while changed:
        changed = False
        low = clean.lower()
        for suf in TEMP_SUFFIXES:
            if low.endswith(suf) and len(clean) > len(suf):
                clean = clean[: -len(suf)]
                changed = True
                break
    # Strip yt-dlp fragment identifiers such as .f137.mp4 or .f251
    clean = re.sub(r"\.f\d+(?=\.[^.]+$|$)", "", clean)
    return clean.strip() or name


def derive_file_format(clean_name: str) -> str:
    """Derive a crisp uppercase 2-4 char format badge (e.g., ISO, MP4, ZIP, PDF, TAR, BIN)."""
    low = clean_name.lower()
    # Compound tar archives
    for tar_suf in (".tar.gz", ".tar.xz", ".tar.zst", ".tar.bz2", ".tar.lz", ".tar.lz4", ".tgz", ".txz", ".tbz2"):
        if low.endswith(tar_suf):
            return "TAR"

    _, ext = os.path.splitext(clean_name)
    if ext.startswith("."):
        ext = ext[1:]
    ext = re.sub(r"[^A-Za-z0-9]", "", ext).upper()
    if not ext:
        return "FILE"
    if ext in LONG_EXT_MAP:
        return LONG_EXT_MAP[ext]
    if 2 <= len(ext) <= 4:
        return ext
    return "FILE"


def parse_aria2_total_length(control_path: str) -> int:
    """
    Safely parse aria2 binary control file (.aria2) v1 header for exact totalLength.
    Layout:
      version (u16 BE) | ext (u32 BE) | info_hash_len (u32 BE) | info_hash (N bytes)
      | piece_len (u32 BE) | total_len (u64 BE)
    """
    try:
        with open(control_path, "rb") as f:
            header = f.read(10)
            if len(header) < 10:
                return 0
            version, _ext, info_hash_len = struct.unpack(">HII", header)
            if version != 1 or info_hash_len > 65536:
                return 0
            if info_hash_len > 0:
                skipped = f.read(info_hash_len)
                if len(skipped) < info_hash_len:
                    return 0
            tail = f.read(12)
            if len(tail) < 12:
                return 0
            _piece_len, total_len = struct.unpack(">IQ", tail)
            if total_len > 0:
                return int(total_len)
    except Exception:
        pass
    return 0


def classify_comm(comm: str, cmdline: str = "") -> Tuple[str, str]:
    """
    Return (ownerType, matchedAppKey).
    ownerType is one of: 'cli', 'browser', 'unknown'.
    """
    c = (comm or "").strip().lower()
    cmd = (cmdline or "").strip().lower()

    # Exact / prefix CLI matches
    for cli_name in CLI_OWNER_NAMES:
        if c == cli_name or c.startswith(cli_name):
            return ("cli", cli_name)

    # Python-wrapped yt-dlp
    if c.startswith("python") and "yt-dlp" in cmd:
        return ("cli", "yt-dlp")

    for br_name in BROWSER_OWNER_NAMES:
        if br_name in c or br_name in cmd:
            return ("browser", br_name)

    return ("unknown", c)


def read_proc_identity(pid: int) -> Tuple[str, str]:
    comm = ""
    cmdline = ""
    try:
        with open(f"/proc/{pid}/comm", "r", encoding="utf-8", errors="ignore") as f:
            comm = f.read().strip()
    except OSError:
        return ("", "")
    try:
        with open(f"/proc/{pid}/cmdline", "rb") as f:
            raw = f.read(512)
            cmdline = raw.replace(b"\x00", b" ").decode("utf-8", errors="ignore").strip()
    except OSError:
        pass
    return (comm, cmdline)


def find_file_owners(target_paths: Set[str]) -> Dict[str, Tuple[int, str, str]]:
    """
    Scan /proc/<pid>/fd strictly for currently active download paths.
    Returns { path: (pid, ownerType, appKey) }.
    """
    results: Dict[str, Tuple[int, str, str]] = {}
    if not target_paths:
        return results

    my_pid = os.getpid()
    remaining = set(target_paths)

    try:
        proc_entries = list(os.scandir("/proc"))
    except OSError:
        return results

    for entry in proc_entries:
        if not remaining:
            break
        if not entry.name.isdigit():
            continue
        pid = int(entry.name)
        if pid == my_pid:
            continue
        fd_dir = os.path.join(entry.path, "fd")
        try:
            with os.scandir(fd_dir) as fds:
                matched_paths: List[str] = []
                for fd_entry in fds:
                    try:
                        link = os.readlink(fd_entry.path)
                    except OSError:
                        continue
                    if link in remaining:
                        matched_paths.append(link)
                if matched_paths:
                    comm, cmdline = read_proc_identity(pid)
                    owner_type, app_key = classify_comm(comm, cmdline)
                    for mp in matched_paths:
                        results[mp] = (pid, owner_type, app_key)
                        remaining.discard(mp)
        except OSError:
            continue

    return results


def normalize_desktop_app_key(app_uri: str) -> str:
    low = (app_uri or "").lower()
    for br in BROWSER_OWNER_NAMES:
        if br in low:
            return br
    base = low.rsplit("/", 1)[-1]
    if base.endswith(".desktop"):
        base = base[:-8]
    return base


class LauncherEntryMonitor:
    """
    Lightweight background thread streaming com.canonical.Unity.LauncherEntry Update
    signals via dbus-monitor to capture exact live browser download progress.
    """

    def __init__(self, wake_cb) -> None:
        self._wake_cb = wake_cb
        self._lock = threading.Lock()
        self._entries: Dict[str, Dict[str, object]] = {}
        self._proc: Optional[subprocess.Popen] = None
        self._stop_event = threading.Event()
        self._thread: Optional[threading.Thread] = None

    def start(self) -> None:
        if not shutil.which("dbus-monitor"):
            return
        self._thread = threading.Thread(target=self._run, name="dbus-launcher-entry", daemon=True)
        self._thread.start()

    def stop(self) -> None:
        self._stop_event.set()
        proc = self._proc
        if proc is not None:
            try:
                proc.terminate()
            except Exception:
                pass
            try:
                proc.wait(timeout=0.5)
            except Exception:
                try:
                    proc.kill()
                except Exception:
                    pass

    def get_progress(self, app_key: str) -> Optional[float]:
        now = time.monotonic()
        with self._lock:
            # 1. Exact browser key match
            if app_key and app_key in self._entries:
                rec = self._entries[app_key]
                if rec.get("visible") and (now - float(rec.get("ts", 0.0))) <= LAUNCHER_STALE_SECONDS:
                    p = float(rec.get("progress", -1.0))
                    if 0.005 < p <= 1.0:
                        return p
            # 2. If only one browser is actively reporting progress, match it
            active_recs = [
                rec
                for rec in self._entries.values()
                if rec.get("visible")
                and (now - float(rec.get("ts", 0.0))) <= LAUNCHER_STALE_SECONDS
                and 0.005 < float(rec.get("progress", -1.0)) <= 1.0
            ]
            if len(active_recs) == 1:
                return float(active_recs[0]["progress"])
        return None

    def _commit_block(self, app_uri: str, props: Dict[str, object]) -> None:
        if not app_uri:
            return
        key = normalize_desktop_app_key(app_uri)
        if not key:
            return
        now = time.monotonic()
        with self._lock:
            prev = self._entries.get(key, {"visible": False, "progress": -1.0, "ts": 0.0})
            visible = bool(props["progress-visible"]) if "progress-visible" in props else bool(prev["visible"])
            progress = float(props["progress"]) if "progress" in props else float(prev["progress"])
            changed = (visible != prev["visible"]) or (abs(progress - float(prev["progress"])) >= 0.002)
            self._entries[key] = {
                "visible": visible,
                "progress": progress,
                "ts": now,
            }
        if changed and visible:
            self._wake_cb()

    def _run(self) -> None:
        cmd = [
            "dbus-monitor",
            "--session",
            "type='signal',interface='com.canonical.Unity.LauncherEntry',member='Update'",
        ]
        try:
            self._proc = subprocess.Popen(
                cmd,
                stdout=subprocess.PIPE,
                stderr=subprocess.DEVNULL,
                text=True,
                bufsize=1,
            )
        except Exception:
            return

        in_block = False
        in_dict_entry = False
        current_app = ""
        current_key = ""
        current_props: Dict[str, object] = {}

        assert self._proc.stdout is not None
        for raw_line in self._proc.stdout:
            if self._stop_event.is_set():
                break
            line = raw_line.strip()
            if line.startswith("signal ") and "LauncherEntry" in line and "member=Update" in line:
                if in_block and current_app:
                    self._commit_block(current_app, current_props)
                in_block = True
                in_dict_entry = False
                current_app = ""
                current_key = ""
                current_props = {}
                continue

            if not in_block:
                continue

            if line.startswith("signal ") or line.startswith("method "):
                if current_app:
                    self._commit_block(current_app, current_props)
                in_block = False
                continue

            if line.startswith("dict entry("):
                in_dict_entry = True
                current_key = ""
                continue

            if in_dict_entry:
                if line == ")":
                    in_dict_entry = False
                    current_key = ""
                    continue
                if not current_key and line.startswith('string "'):
                    m = re.match(r'^string "([^"]*)"', line)
                    if m:
                        current_key = m.group(1)
                    continue
                if current_key == "progress" and "double " in line:
                    m = re.search(r"double\s+([0-9eE.+\-]+)", line)
                    if m:
                        try:
                            current_props["progress"] = float(m.group(1))
                        except ValueError:
                            pass
                elif current_key == "progress-visible" and "boolean " in line:
                    if "boolean true" in line:
                        current_props["progress-visible"] = True
                    elif "boolean false" in line:
                        current_props["progress-visible"] = False
            else:
                if not current_app and line.startswith('string "'):
                    m = re.match(r'^string "([^"]*)"', line)
                    if m:
                        current_app = m.group(1)
                elif line == "]":
                    if current_app:
                        self._commit_block(current_app, current_props)
                    in_block = False

        if in_block and current_app:
            self._commit_block(current_app, current_props)


class TrackedDownload:
    """In-memory state for one active download."""

    def __init__(self, path: str, is_direct: bool = False, aria2_control: str = "") -> None:
        self.path = path
        self.is_direct = is_direct
        self.aria2_control = aria2_control
        self.created_at = time.monotonic()
        self.last_size = -1
        self.last_growth_at = self.created_at
        self.samples: deque = deque(maxlen=10)
        self.speed_bps: float = 0.0
        self.pid: int = 0
        self.owner_type: str = "unknown"
        self.app_key: str = ""
        self.last_owner_check: float = 0.0
        self.closed_write: bool = False

    def record_size(self, size: int, now: float) -> None:
        if self.last_size >= 0 and size > self.last_size:
            self.last_growth_at = now
            self.closed_write = False
        elif self.last_size < 0:
            self.last_growth_at = now
        self.last_size = size
        self.samples.append((now, size))

        # Compute smooth rolling window speed (up to ~2.5s window)
        while len(self.samples) > 2 and (now - self.samples[0][0]) > 2.8:
            self.samples.popleft()
        if len(self.samples) >= 2:
            t0, s0 = self.samples[0]
            dt = now - t0
            if dt >= 0.15:
                delta = max(0, size - s0)
                inst = delta / dt
                if self.speed_bps <= 0.0:
                    self.speed_bps = inst
                else:
                    self.speed_bps = 0.65 * inst + 0.35 * self.speed_bps


class DownloadWatcher:
    def __init__(self, download_dir: str) -> None:
        self.download_dir = download_dir
        self._stop = False
        self._cmd_lock = threading.Lock()
        self._pending_cmds: List[dict] = []

        # Self-pipe to wake select() from stdin / dbus / signal handlers with 0% CPU overhead
        self._wake_r, self._wake_w = os.pipe()
        os.set_blocking(self._wake_r, False)
        os.set_blocking(self._wake_w, False)

        # Load libc inotify
        libc_name = ctypes.util.find_library("c") or "libc.so.6"
        self._libc = ctypes.CDLL(libc_name, use_errno=True)
        self._libc.inotify_init1.argtypes = [ctypes.c_int]
        self._libc.inotify_init1.restype = ctypes.c_int
        self._libc.inotify_add_watch.argtypes = [ctypes.c_int, ctypes.c_char_p, ctypes.c_uint32]
        self._libc.inotify_add_watch.restype = ctypes.c_int

        self._inotify_fd = self._libc.inotify_init1(IN_NONBLOCK | IN_CLOEXEC)
        if self._inotify_fd < 0:
            err = ctypes.get_errno()
            raise OSError(err, f"inotify_init1 failed: {os.strerror(err)}")

        self._wd = self._libc.inotify_add_watch(
            self._inotify_fd,
            os.fsencode(self.download_dir),
            WATCH_MASK,
        )
        if self._wd < 0:
            err = ctypes.get_errno()
            raise OSError(err, f"inotify_add_watch failed for {self.download_dir}: {os.strerror(err)}")

        self._launcher = LauncherEntryMonitor(self._wake)

        # Tracked state
        self._active: Dict[str, TrackedDownload] = {}
        # Newly created regular files being observed briefly to detect curl/wget growth
        self._candidates: Dict[str, Tuple[int, float]] = {}
        # Aborted browser paths ignored until removed from disk
        self._ignored_paths: Set[str] = set()
        self._last_emitted_json: str = ""
        self._last_emitted_count: int = 0
        self._last_emit_ts: float = 0.0
        self._had_emitted_active: bool = False

    def _wake(self) -> None:
        try:
            os.write(self._wake_w, b"x")
        except OSError:
            pass

    def _drain_wake(self) -> None:
        while True:
            try:
                data = os.read(self._wake_r, 256)
                if not data:
                    break
            except BlockingIOError:
                break
            except OSError:
                break

    def _start_stdin_reader(self) -> None:
        def _reader() -> None:
            try:
                for line in sys.stdin:
                    raw = line.strip()
                    if not raw:
                        continue
                    try:
                        obj = json.loads(raw)
                        if isinstance(obj, dict):
                            with self._cmd_lock:
                                self._pending_cmds.append(obj)
                            self._wake()
                    except json.JSONDecodeError:
                        continue
            except Exception:
                pass
            finally:
                # Stdin closed (parent Quickshell exited) -> terminate cleanly
                self._stop = True
                self._wake()

        t = threading.Thread(target=_reader, name="stdin-cmd-reader", daemon=True)
        t.start()

    def _scan_existing_temp_files(self) -> None:
        """Pick up any temp-suffix downloads already running at startup."""
        try:
            entries = list(os.scandir(self.download_dir))
        except OSError:
            return
        names = {e.name for e in entries}
        for e in entries:
            if e.name.startswith("."):
                continue
            try:
                if not e.is_file(follow_symlinks=False):
                    continue
            except OSError:
                continue
            full_path = os.path.join(self.download_dir, e.name)
            if full_path in self._ignored_paths:
                continue
            low = e.name.lower()
            if low.endswith(".aria2"):
                data_name = e.name[:-6]
                data_path = os.path.join(self.download_dir, data_name)
                if data_name in names and os.path.isfile(data_path):
                    if data_path not in self._active:
                        self._active[data_path] = TrackedDownload(data_path, is_direct=False, aria2_control=full_path)
                continue
            if has_temp_suffix(e.name):
                if full_path not in self._active:
                    self._active[full_path] = TrackedDownload(full_path, is_direct=False)

    def _read_inotify_events(self) -> None:
        now = time.monotonic()
        while True:
            try:
                buf = os.read(self._inotify_fd, 65536)
            except BlockingIOError:
                break
            except OSError as exc:
                if exc.errno in (errno.EAGAIN, errno.EWOULDBLOCK):
                    break
                break
            if not buf:
                break

            offset = 0
            buflen = len(buf)
            while offset + INOTIFY_HEADER_SIZE <= buflen:
                _wd, mask, _cookie, name_len = struct.unpack_from(INOTIFY_HEADER_FMT, buf, offset)
                offset += INOTIFY_HEADER_SIZE
                raw_name = buf[offset : offset + name_len]
                offset += name_len

                if mask & IN_Q_OVERFLOW:
                    self._scan_existing_temp_files()
                    continue
                if mask & IN_ISDIR:
                    continue

                name_bytes = raw_name.split(b"\x00", 1)[0]
                if not name_bytes:
                    continue
                name = os.fsdecode(name_bytes)
                if name.startswith("."):
                    continue

                full_path = os.path.join(self.download_dir, name)
                self._handle_fs_event(name, full_path, mask, now)

    def _is_placeholder_for_active_temp(self, path: str) -> bool:
        """Check if a 0-byte file is Firefox's placeholder alongside <file>.part."""
        for suf in BROWSER_SUFFIXES:
            if (path + suf) in self._active or os.path.exists(path + suf):
                try:
                    if os.path.getsize(path) == 0:
                        return True
                except OSError:
                    return True
        return False

    def _handle_fs_event(self, name: str, full_path: str, mask: int, now: float) -> None:
        low = name.lower()

        if mask & (IN_DELETE | IN_MOVED_FROM):
            self._ignored_paths.discard(full_path)
            self._candidates.pop(full_path, None)
            self._active.pop(full_path, None)
            # If an .aria2 control file was deleted, finish the associated data download
            if low.endswith(".aria2"):
                data_path = full_path[:-6]
                dl = self._active.get(data_path)
                if dl and dl.aria2_control == full_path:
                    self._active.pop(data_path, None)
            return

        if mask & IN_CLOSE_WRITE:
            self._candidates.pop(full_path, None)
            dl = self._active.get(full_path)
            if dl:
                if dl.is_direct:
                    # Direct download closed its file handle -> completed
                    self._active.pop(full_path, None)
                else:
                    dl.closed_write = True
            return

        if mask & (IN_CREATE | IN_MOVED_TO):
            if full_path in self._ignored_paths:
                return
            if low.endswith(".aria2"):
                data_path = full_path[:-6]
                if data_path in self._ignored_paths:
                    return
                if data_path in self._active:
                    self._active[data_path].aria2_control = full_path
                    self._active[data_path].is_direct = False
                elif os.path.isfile(data_path):
                    self._active[data_path] = TrackedDownload(data_path, is_direct=False, aria2_control=full_path)
                self._candidates.pop(data_path, None)
                return

            if has_temp_suffix(name):
                # Remove any candidate for the placeholder base file
                for suf in BROWSER_SUFFIXES:
                    if low.endswith(suf):
                        base = full_path[: -len(suf)]
                        self._candidates.pop(base, None)
                        if base in self._active and self._active[base].is_direct:
                            try:
                                if os.path.getsize(base) == 0:
                                    self._active.pop(base, None)
                            except OSError:
                                self._active.pop(base, None)
                if full_path not in self._active:
                    self._active[full_path] = TrackedDownload(full_path, is_direct=False)
                return

            # Regular file created: check if companion .aria2 already exists
            aria2_ctrl = full_path + ".aria2"
            if os.path.isfile(aria2_ctrl):
                self._active[full_path] = TrackedDownload(full_path, is_direct=False, aria2_control=aria2_ctrl)
                return

            # Ignore 0-byte placeholder created alongside a browser .part file
            if self._is_placeholder_for_active_temp(full_path):
                return

            # Add as direct-download candidate (e.g. curl -o / wget) to check byte growth
            if full_path not in self._active:
                try:
                    sz = os.path.getsize(full_path)
                except OSError:
                    return
                self._candidates[full_path] = (sz, now)

    def _process_commands(self) -> bool:
        cmds: List[dict] = []
        with self._cmd_lock:
            if self._pending_cmds:
                cmds = self._pending_cmds[:]
                self._pending_cmds.clear()

        if not cmds:
            return False

        for cmd in cmds:
            action = str(cmd.get("cmd", "")).strip().lower()
            if action == "abort":
                self._handle_abort(cmd)
        return True

    def _safe_unlink(self, path: str) -> None:
        if not path:
            return
        try:
            real_target = os.path.realpath(path)
            if os.path.dirname(real_target) != self.download_dir:
                return
            os.unlink(real_target)
        except OSError:
            pass

    def _handle_abort(self, cmd: dict) -> None:
        path = str(cmd.get("path", "")).strip()
        if not path:
            return
        req_pid = int(cmd.get("pid") or 0)
        req_owner_type = str(cmd.get("ownerType") or "").strip().lower()

        dl = self._active.get(path)
        aria2_ctrl = dl.aria2_control if dl else (path + ".aria2" if os.path.exists(path + ".aria2") else "")

        # Refresh owner info if missing before deciding CLI vs browser
        if req_pid <= 0 and dl and dl.pid > 0:
            req_pid = dl.pid
        if not req_owner_type and dl:
            req_owner_type = dl.owner_type

        if req_owner_type == "cli" and req_pid > 0:
            # Verify /proc/<pid>/comm still matches an allowed CLI downloader (NEVER kill browser/shell)
            comm, cmdline = read_proc_identity(req_pid)
            verified_type, _ = classify_comm(comm, cmdline)
            if verified_type == "cli":
                try:
                    os.kill(req_pid, signal.SIGTERM)
                except OSError:
                    pass
                time.sleep(0.2)
            self._safe_unlink(path)
            if aria2_ctrl:
                self._safe_unlink(aria2_ctrl)
        else:
            # Browser or unknown: NEVER kill the process; unlink partial + 0-byte placeholder
            self._safe_unlink(path)
            if aria2_ctrl:
                self._safe_unlink(aria2_ctrl)
            low = path.lower()
            for suf in BROWSER_SUFFIXES:
                if low.endswith(suf):
                    placeholder = path[: -len(suf)]
                    try:
                        if os.path.isfile(placeholder) and os.path.getsize(placeholder) == 0:
                            self._safe_unlink(placeholder)
                            self._ignored_paths.add(placeholder)
                    except OSError:
                        pass
                    break
            self._ignored_paths.add(path)

        self._active.pop(path, None)
        self._candidates.pop(path, None)

    def _prune_ignored(self) -> None:
        if not self._ignored_paths:
            return
        gone = {p for p in self._ignored_paths if not os.path.exists(p)}
        self._ignored_paths.difference_update(gone)

    def _evaluate_candidates(self, now: float) -> None:
        if not self._candidates:
            return
        to_remove: List[str] = []
        for path, (prev_size, first_seen) in list(self._candidates.items()):
            if path in self._ignored_paths or path in self._active:
                to_remove.append(path)
                continue
            if self._is_placeholder_for_active_temp(path):
                to_remove.append(path)
                continue
            try:
                cur_size = os.path.getsize(path)
            except OSError:
                to_remove.append(path)
                continue

            if cur_size > prev_size:
                # Actively growing regular file -> promote to direct download!
                dl = TrackedDownload(path, is_direct=True)
                dl.record_size(prev_size, first_seen)
                dl.record_size(cur_size, now)
                self._active[path] = dl
                to_remove.append(path)
            elif (now - first_seen) >= CANDIDATE_MAX_IDLE_SECONDS:
                to_remove.append(path)

        for p in to_remove:
            self._candidates.pop(p, None)

    def _update_active_and_build_snapshot(self, now: float) -> List[dict]:
        # Remove files that disappeared or completed
        for path, dl in list(self._active.items()):
            if path in self._ignored_paths or not os.path.isfile(path):
                self._active.pop(path, None)
                continue
            if dl.aria2_control and not os.path.isfile(dl.aria2_control):
                self._active.pop(path, None)
                continue
            try:
                size = os.path.getsize(path)
            except OSError:
                self._active.pop(path, None)
                continue
            dl.record_size(size, now)

        # Refresh /proc/<pid>/fd owners strictly for active downloads that need it
        need_owner: Set[str] = set()
        for path, dl in self._active.items():
            if dl.pid <= 0 or (now - dl.last_owner_check) >= OWNER_REFRESH_SECONDS or not os.path.exists(f"/proc/{dl.pid}"):
                need_owner.add(path)
                if dl.aria2_control:
                    need_owner.add(dl.aria2_control)

        if need_owner:
            found = find_file_owners(need_owner)
            for path, dl in self._active.items():
                if path in need_owner:
                    dl.last_owner_check = now
                    info = found.get(path) or (found.get(dl.aria2_control) if dl.aria2_control else None)
                    if info:
                        dl.pid, dl.owner_type, dl.app_key = info
                    else:
                        dl.pid = 0
                        # Infer ownerType from temp suffix if process fd wasn't readable
                        low = path.lower()
                        if dl.aria2_control:
                            dl.owner_type = "cli"
                            dl.app_key = "aria2c"
                        elif low.endswith(".ytdl"):
                            dl.owner_type = "cli"
                            dl.app_key = "yt-dlp"
                        elif any(low.endswith(s) for s in BROWSER_SUFFIXES):
                            dl.owner_type = "browser"
                            dl.app_key = ""
                        else:
                            dl.owner_type = "unknown"
                            dl.app_key = ""

        # Prune direct downloads that stopped growing AND have no active open FD
        for path, dl in list(self._active.items()):
            if dl.is_direct and (now - dl.last_growth_at) >= DIRECT_STAGNANT_SECONDS and dl.pid <= 0:
                self._active.pop(path, None)
                continue
            # Also prune closed temp files that no longer grow and have no open FD after grace period
            if dl.closed_write and (now - dl.last_growth_at) >= 1.5 and dl.pid <= 0:
                self._active.pop(path, None)

        # Build sorted snapshot
        items: List[dict] = []
        for path, dl in sorted(self._active.items(), key=lambda kv: kv[1].created_at):
            raw_name = os.path.basename(path)
            clean_name = strip_temp_suffixes(raw_name)
            fmt = derive_file_format(clean_name)
            downloaded = max(0, dl.last_size)

            total_bytes = 0
            progress = -1.0

            # 1. Exact .aria2 control file totalLength
            if dl.aria2_control:
                aria_total = parse_aria2_total_length(dl.aria2_control)
                if aria_total > 0:
                    total_bytes = aria_total
                    progress = min(1.0, max(0.0, downloaded / float(aria_total)))

            # 2. Native browser com.canonical.Unity.LauncherEntry progress
            if progress < 0.0 and dl.owner_type == "browser":
                lp = self._launcher.get_progress(dl.app_key)
                if lp is not None and 0.005 < lp <= 1.0:
                    progress = min(1.0, max(0.0, lp))
                    if downloaded > 0:
                        total_bytes = max(downloaded, int(downloaded / progress))

            # Zero out speed smoothly if stagnant > 1.8s
            speed_bps = int(round(dl.speed_bps)) if (now - dl.last_growth_at) < 1.8 else 0

            items.append(
                {
                    "id": path,
                    "path": path,
                    "fileName": clean_name,
                    "fileFormat": fmt,
                    "downloadedBytes": downloaded,
                    "totalBytes": total_bytes,
                    "progress": round(progress, 4) if progress >= 0.0 else -1,
                    "speedBps": max(0, speed_bps),
                    "pid": dl.pid,
                    "ownerType": dl.owner_type,
                }
            )
        return items

    def _emit(self, items: List[dict], force: bool = False) -> None:
        if not items and not self._had_emitted_active and not force:
            return
        now = time.monotonic()
        structural_change = len(items) != self._last_emitted_count
        if not force and not structural_change and (now - self._last_emit_ts) < 0.18:
            return
        payload = json.dumps({"downloads": items}, separators=(",", ":"))
        if not force and payload == self._last_emitted_json:
            return
        self._last_emitted_json = payload
        self._last_emitted_count = len(items)
        self._last_emit_ts = now
        self._had_emitted_active = len(items) > 0
        try:
            sys.stdout.write(payload + "\n")
            sys.stdout.flush()
        except BrokenPipeError:
            self._stop = True

    def run(self) -> None:
        self._launcher.start()
        self._start_stdin_reader()
        self._scan_existing_temp_files()

        if self._active:
            items = self._update_active_and_build_snapshot(time.monotonic())
            self._emit(items, force=True)

        while not self._stop:
            busy = bool(self._active or self._candidates)
            timeout = ACTIVE_TICK_SECONDS if busy else None

            try:
                ready, _, _ = select.select([self._inotify_fd, self._wake_r], [], [], timeout)
            except InterruptedError:
                continue
            except ValueError:
                break

            if self._wake_r in ready:
                self._drain_wake()
            if self._inotify_fd in ready:
                self._read_inotify_events()

            cmd_processed = self._process_commands()
            if self._stop:
                break

            now = time.monotonic()
            self._prune_ignored()
            self._evaluate_candidates(now)

            if self._active or self._had_emitted_active or cmd_processed:
                items = self._update_active_and_build_snapshot(now)
                self._emit(items, force=cmd_processed)

        self.close()

    def close(self) -> None:
        self._launcher.stop()
        for fd in (self._inotify_fd, self._wake_r, self._wake_w):
            try:
                if fd >= 0:
                    os.close(fd)
            except OSError:
                pass


def main() -> int:
    download_dir = resolve_download_dir()
    watcher = DownloadWatcher(download_dir)

    def _handle_sig(_signum, _frame):
        watcher._stop = True
        watcher._wake()

    signal.signal(signal.SIGTERM, _handle_sig)
    signal.signal(signal.SIGINT, _handle_sig)

    try:
        watcher.run()
    except KeyboardInterrupt:
        watcher.close()
    return 0


if __name__ == "__main__":
    sys.exit(main())
