#!/usr/bin/env python3
"""Reticle Shell — Auto-OSK Text Input Focus Daemon (Phase 10 Patch Pass).

Watches native Wayland text-input focus via zwp_input_method_v2 helper
(`~/.local/bin/reticle-osk-focus`) plus optional AT-SPI2 fallback for
Electron/XWayland windows. Strictly shows/hides OSK ONLY when:
  - TabletService.tabletMode is true (from reticle-tablet-state.json / tabletModeManual)
  - autoOskEnabled is true in ~/.config/reticle/settings.json
  - Never steals compositor input-method ownership if fcitx5/ibus-daemon is active.
"""

from __future__ import annotations

import argparse
import fcntl
import json
import os
import selectors
import shutil
import signal
import socket
import subprocess
import sys
import tempfile
import threading
import time
from pathlib import Path
from typing import Any


def _runtime_dir() -> Path:
    base = os.environ.get("XDG_RUNTIME_DIR", "").strip()
    if base and Path(base).is_dir():
        return Path(base)
    return Path(f"/run/user/{os.getuid()}") if Path(f"/run/user/{os.getuid()}").is_dir() else Path("/tmp")


def _config_dir() -> Path:
    xdg = os.environ.get("XDG_CONFIG_HOME", "").strip()
    return Path(os.path.expanduser(xdg)) if xdg else (Path.home() / ".config")


RUNTIME_DIR = _runtime_dir()
LOCK_PATH = RUNTIME_DIR / "reticle-osk-focus.lock"
SOCK_PATH = RUNTIME_DIR / "reticle-osk-focus.sock"
STATE_PATH = RUNTIME_DIR / "reticle-osk-focus-state.json"
OSK_RECT_PATH = RUNTIME_DIR / "reticle-osk-rect.json"
LAUNCHER_RECT_PATH = RUNTIME_DIR / "reticle-launcher-rect.json"
TABLET_STATE_PATH = RUNTIME_DIR / "reticle-tablet-state.json"
SETTINGS_PATH = _config_dir() / "reticle" / "settings.json"
HELPER_BIN = Path.home() / ".local" / "bin" / "reticle-osk-focus"

HIDE_DEBOUNCE_SEC = 0.180
OUTSIDE_TAP_DEBOUNCE_SEC = 0.150


def _atomic_write(target: Path, content: str) -> None:
    target.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(prefix=f".{target.name}.", dir=str(target.parent))
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            fh.write(content)
            fh.flush()
        os.replace(tmp_name, target)
    except Exception:
        try:
            os.unlink(tmp_name)
        except OSError:
            pass
        raise


def _resolve_hyprland_env() -> dict[str, str]:
    env = os.environ.copy()
    hypr_root = RUNTIME_DIR / "hypr"
    cur_sig = env.get("HYPRLAND_INSTANCE_SIGNATURE", "").strip()
    if cur_sig and (hypr_root / cur_sig / ".socket.sock").exists():
        return env
    best_sig = ""
    best_mtime = -1.0
    if hypr_root.is_dir():
        for sock in hypr_root.glob("*/.socket.sock"):
            try:
                st = sock.stat()
                if st.st_mtime > best_mtime:
                    best_mtime = st.st_mtime
                    best_sig = sock.parent.name
            except OSError:
                continue
    if best_sig:
        env["HYPRLAND_INSTANCE_SIGNATURE"] = best_sig
    return env


def _run_detached(cmd: list[str]) -> None:
    try:
        subprocess.Popen(
            cmd,
            env=_resolve_hyprland_env(),
            stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            start_new_session=True,
        )
    except OSError:
        pass


def _acquire_lock(replace: bool) -> int:
    LOCK_PATH.parent.mkdir(parents=True, exist_ok=True)
    fd = os.open(str(LOCK_PATH), os.O_CREAT | os.O_RDWR, 0o600)
    try:
        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        if not replace:
            os.close(fd)
            return -1
        try:
            os.lseek(fd, 0, os.SEEK_SET)
            raw_pid = os.read(fd, 32).decode("ascii", errors="ignore").strip()
            old_pid = int(raw_pid) if raw_pid.isdigit() else 0
            if old_pid > 1 and old_pid != os.getpid():
                os.kill(old_pid, signal.SIGTERM)
        except OSError:
            pass
        deadline = time.monotonic() + 1.5
        acquired = False
        while time.monotonic() < deadline:
            try:
                fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
                acquired = True
                break
            except BlockingIOError:
                time.sleep(0.05)
        if not acquired:
            os.close(fd)
            return -1
    os.ftruncate(fd, 0)
    os.lseek(fd, 0, os.SEEK_SET)
    os.write(fd, f"{os.getpid()}\n".encode("ascii"))
    return fd


def _external_ime_running() -> str:
    for proc_name in ("fcitx5", "ibus-daemon"):
        try:
            res = subprocess.run(
                ["pgrep", "-x", proc_name],
                capture_output=True,
                text=True,
                check=False,
            )
            if res.returncode == 0 and res.stdout.strip():
                return proc_name
        except OSError:
            pass
    return ""


class OskFocusDaemon:
    def __init__(self, *, debug: bool = False) -> None:
        self.debug = debug
        self.selector = selectors.DefaultSelector()
        self.running = True
        self._settings_mtime: float = 0.0
        self.auto_osk_enabled: bool = True
        self.tablet_mode_manual: bool = False
        self._refresh_settings()

        self.focused: bool = False
        self._auto_shown: bool = False
        self._hide_at: float = 0.0
        self._outside_hide_at: float = 0.0

        self.wayland_proc: subprocess.Popen[str] | None = None
        self.wayland_active: bool = False
        self._wayland_buf: str = ""
        self.external_ime: str = _external_ime_running()

        self.atspi_active: bool = False
        self._atspi_read_fd: int = -1
        self._atspi_write_fd: int = -1
        self._atspi_buf: str = ""
        self._atspi_loop: Any = None

        self._sock_server: socket.socket | None = None
        self._setup_control_socket()
        self._start_wayland_helper()
        self._start_atspi_watcher()
        self._write_state()

    def _dbg(self, msg: str) -> None:
        if self.debug:
            sys.stderr.write(f"[reticle_osk_focus] {time.monotonic():.3f} {msg}\n")
            sys.stderr.flush()

    def _is_osk_rect_visible(self) -> bool:
        if not OSK_RECT_PATH.is_file():
            return False
        try:
            data = json.loads(OSK_RECT_PATH.read_text(encoding="utf-8", errors="replace"))
            return isinstance(data, dict) and data.get("visible") is True
        except (OSError, json.JSONDecodeError):
            return False

    def _is_launcher_open(self) -> bool:
        if not LAUNCHER_RECT_PATH.is_file():
            return False
        try:
            data = json.loads(LAUNCHER_RECT_PATH.read_text(encoding="utf-8", errors="replace"))
            return isinstance(data, dict) and data.get("open") is True
        except (OSError, json.JSONDecodeError):
            return False

    def _read_settings_mtime(self) -> float:
        try:
            return SETTINGS_PATH.stat().st_mtime
        except OSError:
            return 0.0

    def _refresh_settings(self) -> None:
        mtime = self._read_settings_mtime()
        if mtime == self._settings_mtime and mtime != 0.0:
            return
        self._settings_mtime = mtime
        if not SETTINGS_PATH.is_file():
            return
        try:
            raw = json.loads(SETTINGS_PATH.read_text(encoding="utf-8", errors="replace"))
            if isinstance(raw, dict):
                self.auto_osk_enabled = bool(raw.get("autoOskEnabled", True))
                self.tablet_mode_manual = bool(raw.get("tabletModeManual", False))
        except (OSError, json.JSONDecodeError):
            pass

    def _is_tablet_mode(self) -> bool:
        if self.tablet_mode_manual:
            return True
        if TABLET_STATE_PATH.is_file():
            try:
                data = json.loads(TABLET_STATE_PATH.read_text(encoding="utf-8", errors="replace"))
                if isinstance(data, dict) and data.get("tabletMode") is True:
                    return True
            except (OSError, json.JSONDecodeError):
                pass
        return False

    def _backend_label(self) -> str:
        parts: list[str] = []
        if self.wayland_active:
            parts.append("Wayland input-method-v2")
        elif self.external_ime:
            parts.append(f"Yielded to {self.external_ime}")
        if self.atspi_active:
            parts.append("AT-SPI2")
        if not parts:
            return "Unavailable (missing helper/AT-SPI2)"
        return " + ".join(parts)

    def _write_state(self) -> None:
        payload = {
            "daemonRunning": True,
            "backend": self._backend_label(),
            "waylandActive": self.wayland_active,
            "atspiActive": self.atspi_active,
            "externalIme": self.external_ime,
            "autoOskEnabled": self.auto_osk_enabled,
            "focused": self.focused,
            "ts": time.time(),
        }
        try:
            _atomic_write(STATE_PATH, json.dumps(payload, separators=(",", ":")) + "\n")
        except OSError:
            pass

    def _start_wayland_helper(self) -> None:
        if self.external_ime:
            return
        bin_path = str(HELPER_BIN) if HELPER_BIN.is_file() else (shutil.which("reticle-osk-focus") or "")
        if not bin_path:
            return
        try:
            proc = subprocess.Popen(
                [bin_path],
                stdout=subprocess.PIPE,
                stderr=subprocess.DEVNULL,
                text=True,
                bufsize=1,
            )
            self.wayland_proc = proc
            if proc.stdout is not None:
                os.set_blocking(proc.stdout.fileno(), False)
                self.selector.register(proc.stdout.fileno(), selectors.EVENT_READ, data="wayland")
        except OSError:
            self.wayland_proc = None

    def _stop_wayland_helper(self) -> None:
        if self.wayland_proc is not None:
            proc = self.wayland_proc
            self.wayland_proc = None
            if proc.stdout is not None:
                try:
                    self.selector.unregister(proc.stdout.fileno())
                except Exception:
                    pass
            try:
                proc.terminate()
                proc.wait(timeout=1.0)
            except Exception:
                try:
                    proc.kill()
                except Exception:
                    pass
        self.wayland_active = False

    def _start_atspi_watcher(self) -> None:
        try:
            import gi

            gi.require_version("Atspi", "2.0")
            from gi.repository import Atspi, GLib
        except Exception:
            return

        r_fd, w_fd = os.pipe()
        os.set_blocking(r_fd, False)
        self._atspi_read_fd = r_fd
        self._atspi_write_fd = w_fd
        self.selector.register(r_fd, selectors.EVENT_READ, data="atspi")

        editable_roles = {
            Atspi.Role.TEXT,
            Atspi.Role.PASSWORD_TEXT,
            Atspi.Role.ENTRY,
            Atspi.Role.TERMINAL,
            Atspi.Role.DOCUMENT_TEXT,
            Atspi.Role.DOCUMENT_WEB,
            Atspi.Role.COMBO_BOX,
            Atspi.Role.SPIN_BUTTON,
            Atspi.Role.PARAGRAPH,
        }

        def _worker() -> None:
            try:
                Atspi.init()
            except Exception:
                return
            loop = GLib.MainLoop()
            self._atspi_loop = loop

            def _on_focus(event: Any) -> None:
                try:
                    src = event.source
                    if src is None:
                        return
                    role = src.get_role()
                    if role not in editable_roles:
                        return
                    states = src.get_state_set()
                    if role != Atspi.Role.TERMINAL and not states.contains(Atspi.StateType.EDITABLE):
                        return
                    active = bool(event.detail1)
                    msg = json.dumps({"event": "focus", "active": active}) + "\n"
                    os.write(w_fd, msg.encode("utf-8"))
                except Exception:
                    pass

            try:
                listener = Atspi.EventListener.new(_on_focus)
                listener.register("object:state-changed:focused")
                self.atspi_active = True
                os.write(w_fd, b'{"event":"atspi_ready"}\n')
                loop.run()
            except Exception:
                pass

        th = threading.Thread(target=_worker, name="reticle-atspi-osk", daemon=True)
        th.start()

    def _handle_focus_event(self, active: bool) -> None:
        self._refresh_settings()
        self.focused = bool(active)
        if self.focused:
            self._hide_at = 0.0
            self._outside_hide_at = 0.0
            if self.auto_osk_enabled and self._is_tablet_mode():
                self._auto_shown = True
                self._dbg("focus active in tabletMode -> osk showAuto")
                _run_detached(["qs", "-c", "reticle", "ipc", "call", "osk", "showAuto"])
        else:
            if self._auto_shown or self._is_osk_rect_visible():
                self._hide_at = time.monotonic() + HIDE_DEBOUNCE_SEC
                self._dbg("focus deactivated -> scheduled osk hide")
        self._write_state()

    def _on_wayland_readable(self) -> None:
        if self.wayland_proc is None or self.wayland_proc.stdout is None:
            return
        fd = self.wayland_proc.stdout.fileno()
        try:
            chunk = os.read(fd, 4096)
        except BlockingIOError:
            return
        except OSError:
            chunk = b""

        if not chunk:
            self._stop_wayland_helper()
            self._write_state()
            return

        self._wayland_buf += chunk.decode("utf-8", errors="replace")
        while "\n" in self._wayland_buf:
            line, self._wayland_buf = self._wayland_buf.split("\n", 1)
            s = line.strip()
            if not s:
                continue
            try:
                msg = json.loads(s)
            except json.JSONDecodeError:
                continue
            ev = msg.get("event")
            if ev == "ready":
                self.wayland_active = True
                self._write_state()
            elif ev == "unavailable":
                self._stop_wayland_helper()
                self._write_state()
                return
            elif ev == "focus":
                self._handle_focus_event(bool(msg.get("active", False)))

    def _on_atspi_readable(self) -> None:
        if self._atspi_read_fd < 0:
            return
        try:
            chunk = os.read(self._atspi_read_fd, 4096)
        except BlockingIOError:
            return
        except OSError:
            return
        if not chunk:
            return
        self._atspi_buf += chunk.decode("utf-8", errors="replace")
        while "\n" in self._atspi_buf:
            line, self._atspi_buf = self._atspi_buf.split("\n", 1)
            s = line.strip()
            if not s:
                continue
            try:
                msg = json.loads(s)
            except json.JSONDecodeError:
                continue
            if msg.get("event") == "atspi_ready":
                self.atspi_active = True
                self._write_state()
            elif msg.get("event") == "focus":
                self._handle_focus_event(bool(msg.get("active", False)))

    def _setup_control_socket(self) -> None:
        try:
            if SOCK_PATH.exists():
                SOCK_PATH.unlink()
        except OSError:
            pass
        SOCK_PATH.parent.mkdir(parents=True, exist_ok=True)
        srv = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        srv.bind(str(SOCK_PATH))
        os.chmod(str(SOCK_PATH), 0o600)
        srv.listen(8)
        srv.setblocking(False)
        self._sock_server = srv
        self.selector.register(srv.fileno(), selectors.EVENT_READ, data="sock")

    def _on_sock_accept(self) -> None:
        if not self._sock_server:
            return
        try:
            conn, _ = self._sock_server.accept()
        except OSError:
            return
        try:
            conn.settimeout(1.0)
            data = conn.recv(4096).decode("utf-8", errors="replace").strip()
            cmd = json.loads(data) if data else {"cmd": "status"}
            op = str((cmd if isinstance(cmd, dict) else {}).get("cmd") or "status").lower()
            if op == "reload_config":
                self._settings_mtime = 0.0
                self._refresh_settings()
                if not self.auto_osk_enabled and self._auto_shown:
                    self._auto_shown = False
                    self._hide_at = 0.0
                    self._outside_hide_at = 0.0
                    _run_detached(["qs", "-c", "reticle", "ipc", "call", "osk", "hide"])
                self._write_state()
            elif op == "outside_tap":
                if self._is_launcher_open():
                    self._dbg("outside_tap ignored while app launcher is open")
                elif self._is_osk_rect_visible():
                    self._outside_hide_at = time.monotonic() + OUTSIDE_TAP_DEBOUNCE_SEC
                    self._dbg("outside_tap received -> scheduled osk hide")
            resp = self.snapshot()
            conn.sendall((json.dumps(resp) + "\n").encode("utf-8"))
        except Exception as exc:
            try:
                conn.sendall((json.dumps({"ok": False, "error": str(exc)}) + "\n").encode("utf-8"))
            except OSError:
                pass
        finally:
            try:
                conn.close()
            except OSError:
                pass

    def snapshot(self) -> dict[str, Any]:
        return {
            "daemonRunning": True,
            "backend": self._backend_label(),
            "waylandActive": self.wayland_active,
            "atspiActive": self.atspi_active,
            "externalIme": self.external_ime,
            "autoOskEnabled": self.auto_osk_enabled,
            "focused": self.focused,
        }

    def run(self) -> int:
        try:
            while self.running:
                now = time.monotonic()
                deadlines = [t for t in (self._hide_at, self._outside_hide_at) if t > 0.0]
                timeout: float | None = max(0.01, min(deadlines) - now) if deadlines else None
                events = self.selector.select(timeout=timeout)
                for key, _ in events:
                    if key.data == "wayland":
                        self._on_wayland_readable()
                    elif key.data == "atspi":
                        self._on_atspi_readable()
                    elif key.data == "sock":
                        self._on_sock_accept()
                now = time.monotonic()
                if self._hide_at > 0 and now >= self._hide_at:
                    self._hide_at = 0.0
                    if self._is_launcher_open():
                        self._dbg("blur debounce ignored while app launcher is open")
                    elif not self.focused and (self._auto_shown or self._is_osk_rect_visible()):
                        self._auto_shown = False
                        self._outside_hide_at = 0.0
                        self._dbg("blur debounce elapsed -> osk hide")
                        _run_detached(["qs", "-c", "reticle", "ipc", "call", "osk", "hide"])
                if self._outside_hide_at > 0 and now >= self._outside_hide_at:
                    self._outside_hide_at = 0.0
                    if self._is_launcher_open():
                        self._dbg("outside_tap debounce ignored while app launcher is open")
                    elif self._is_osk_rect_visible():
                        self._auto_shown = False
                        self._dbg("outside_tap debounce elapsed -> osk hide")
                        _run_detached(["qs", "-c", "reticle", "ipc", "call", "osk", "hide"])
        finally:
            self.shutdown()
        return 0

    def shutdown(self) -> None:
        self._stop_wayland_helper()
        if self._atspi_loop is not None:
            try:
                self._atspi_loop.quit()
            except Exception:
                pass
        for fd in (self._atspi_read_fd, self._atspi_write_fd):
            if fd >= 0:
                try:
                    self.selector.unregister(fd)
                except Exception:
                    pass
                try:
                    os.close(fd)
                except OSError:
                    pass
        self._atspi_read_fd = -1
        self._atspi_write_fd = -1
        if self._sock_server is not None:
            try:
                self.selector.unregister(self._sock_server.fileno())
            except Exception:
                pass
            try:
                self._sock_server.close()
            except OSError:
                pass
            self._sock_server = None
        for p in (SOCK_PATH, STATE_PATH):
            try:
                if p.exists():
                    p.unlink()
            except OSError:
                pass
        try:
            self.selector.close()
        except Exception:
            pass


def _send_socket_cmd(payload: dict[str, Any]) -> dict[str, Any] | None:
    if not SOCK_PATH.exists():
        return None
    cli = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    try:
        cli.settimeout(2.0)
        cli.connect(str(SOCK_PATH))
        cli.sendall((json.dumps(payload) + "\n").encode("utf-8"))
        chunks: list[bytes] = []
        while True:
            part = cli.recv(4096)
            if not part:
                break
            chunks.append(part)
            if b"\n" in part:
                break
        txt = b"".join(chunks).decode("utf-8", errors="replace").strip()
        if not txt:
            return None
        parsed = json.loads(txt)
        return parsed if isinstance(parsed, dict) else None
    except (OSError, json.JSONDecodeError):
        return None
    finally:
        try:
            cli.close()
        except OSError:
            pass


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description="Reticle Shell Auto-OSK Focus Daemon")
    parser.add_argument("--daemon", action="store_true", help="Run event-driven daemon")
    parser.add_argument("--replace", action="store_true", help="Replace running daemon instance")
    parser.add_argument("--debug", action="store_true", help="Log focus and outside-tap events to stderr")
    parser.add_argument("--status", action="store_true", help="Print JSON status")
    parser.add_argument("--reload-config", action="store_true", help="Reload settings.json")
    args = parser.parse_args(argv[1:])

    if args.daemon:
        lock_fd = _acquire_lock(replace=args.replace)
        if lock_fd < 0:
            return 0
        daemon = OskFocusDaemon(debug=args.debug)
        wake_r, wake_w = os.pipe()
        os.set_blocking(wake_r, False)
        os.set_blocking(wake_w, False)
        daemon.selector.register(wake_r, selectors.EVENT_READ, data="wake")
        signal.set_wakeup_fd(wake_w, warn_on_full_buffer=False)

        def _stop(_sig: int, _frame: Any) -> None:
            daemon.running = False

        signal.signal(signal.SIGTERM, _stop)
        signal.signal(signal.SIGINT, _stop)
        try:
            return daemon.run()
        finally:
            signal.set_wakeup_fd(-1)
            for fd in (wake_r, wake_w):
                try:
                    daemon.selector.unregister(fd)
                except Exception:
                    pass
                try:
                    os.close(fd)
                except OSError:
                    pass
            try:
                os.close(lock_fd)
            except OSError:
                pass
            try:
                LOCK_PATH.unlink()
            except OSError:
                pass

    cmd = {"cmd": "reload_config"} if args.reload_config else {"cmd": "status"}
    resp = _send_socket_cmd(cmd)
    if resp is not None:
        print(json.dumps(resp, indent=2))
        return 0

    print(json.dumps({
        "daemonRunning": False,
        "backend": "Not running",
        "autoOskEnabled": True,
        "focused": False,
    }, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
