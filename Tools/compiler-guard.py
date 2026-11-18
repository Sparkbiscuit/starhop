#!/usr/bin/env python3
"""Stops a runaway Swift compiler before it takes the Mac down.

On 2026-11-18 at 09:16 three swift-frontend processes, from an agent's test compiles of
Widgets/BoothLiveActivity.swift, grew without limit (105, 76 and 64 GB within six minutes), filled
memory and then the disk with swap, and froze the Mac until Nick forced a restart at 12:16. A Swift
compiler bug hung on one function, and each `perl -e 'alarm N'` time limit killed only the swiftc
driver, leaving its compiler running on its own. macOS charged all of it to the Claude app, so the
out-of-memory window showed "Claude 271 GB".

This guard looks at the Swift compilers working on Starhop (this checkout and its worktrees) every two
seconds, and stops one that
- uses more than 8 GB (STARHOP_COMPILER_CAP_GB), counting what macOS has compressed or swapped out;
  a normal compile here stays under 2 GB, or
- has lost its parent (its build or swiftc was stopped), since nothing will read what it makes.
Each stop is a line in build/compiler-guard.log in the main checkout, with the file it was compiling.
It stops only Starhop's compilers, by PID.

  Tools/compiler-guard.py           start the guard in the background unless it's running (the hook in
                                    .claude/settings.json runs this before every shell command)
  Tools/compiler-guard.py --once    check once, in the foreground, and say what it stopped
  Tools/compiler-guard.py --watch   run the guard in the foreground

The guard ends itself after 30 minutes without a Starhop compiler; the next shell command starts it again.
"""
import ctypes
import fcntl
import os
import re
import signal
import struct
import subprocess
import sys
import time
from pathlib import Path

CAP_BYTES = int(float(os.environ.get("STARHOP_COMPILER_CAP_GB", "8")) * 2**30)
INTERVAL = 2.0
IDLE_LIMIT = 30 * 60

here = Path(__file__).resolve().parent.parent
ROOT = Path(re.split(r"/\.claude/worktrees/|/build/release-wt", str(here))[0])
LOG = ROOT / "build" / "compiler-guard.log"
LOCK = ROOT / "build" / "compiler-guard.pid"

_libsystem = ctypes.CDLL("/usr/lib/libSystem.B.dylib")
_starhop_cwd: dict[int, bool] = {}


def footprint(pid: int) -> int:
    """The process's physical footprint, as Activity Monitor's Memory column: resident plus compressed
    and swapped. 0 if the process is gone."""
    buf = ctypes.create_string_buffer(512)
    if _libsystem.proc_pid_rusage(pid, 2, buf) != 0:  # RUSAGE_INFO_V2
        return 0
    return struct.unpack_from("<16s9Q", buf.raw)[8]


def log(line: str) -> None:
    stamp = time.strftime("%Y-%m-%d %H:%M:%S")
    LOG.parent.mkdir(parents=True, exist_ok=True)
    with open(LOG, "a") as f:
        f.write(f"{stamp} {line}\n")
    print(line)


def is_starhop(pid: int, command: str) -> bool:
    if str(ROOT) + "/" in command or re.search(r"-module-name Starhop", command):
        return True
    # A hand-run swiftc from inside build/ can have only relative paths: look at its folder.
    if pid not in _starhop_cwd:
        out = subprocess.run(["lsof", "-a", "-p", str(pid), "-d", "cwd", "-Fn"],
                             capture_output=True, text=True).stdout
        cwd = next((l[1:] for l in out.splitlines() if l.startswith("n")), "")
        _starhop_cwd[pid] = cwd == str(ROOT) or cwd.startswith(str(ROOT) + "/")
    return _starhop_cwd[pid]


def compilers() -> list[tuple[int, int, str]]:
    found = subprocess.run(["pgrep", "-x", "swift-frontend"], capture_output=True, text=True).stdout.split()
    if not found:
        return []
    out = subprocess.run(["ps", "-ww", "-o", "pid=,ppid=,command=", "-p", ",".join(found)],
                         capture_output=True, text=True).stdout
    rows = []
    for line in out.splitlines():
        parts = line.split(None, 2)
        if len(parts) == 3 and parts[0].isdigit() and parts[1].isdigit():
            rows.append((int(parts[0]), int(parts[1]), parts[2]))
    return rows


def stop(pid: int) -> None:
    try:
        os.kill(pid, signal.SIGTERM)
        for _ in range(30):
            time.sleep(0.1)
            os.kill(pid, 0)
        os.kill(pid, signal.SIGKILL)
    except ProcessLookupError:
        pass


def sweep() -> int:
    """Stops what needs stopping; returns how many Starhop compilers are running."""
    rows = compilers()
    live = {pid for pid, _, _ in rows}
    for pid in list(_starhop_cwd):
        if pid not in live:
            del _starhop_cwd[pid]
    count = 0
    for pid, ppid, command in rows:
        if not is_starhop(pid, command):
            continue
        count += 1
        size = footprint(pid)
        reason = None
        if size > CAP_BYTES:
            reason = f"used {size / 2**30:.1f} GB (the cap is {CAP_BYTES / 2**30:g} GB)"
        elif ppid == 1:
            reason = f"lost its parent (a stopped build or swiftc), using {size / 2**30:.1f} GB"
        if reason:
            source = re.search(r"-primary-file (\S+)", command)
            what = source.group(1) if source else command[:300]
            stop(pid)
            log(f"stopped swift-frontend {pid}: {reason}; compiling {what}")
    return count


def watch() -> None:
    LOCK.parent.mkdir(parents=True, exist_ok=True)
    lock = open(LOCK, "a+")
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        return  # another guard is running
    lock.seek(0)
    lock.truncate()
    lock.write(f"{os.getpid()}\n")
    lock.flush()
    last_seen = time.monotonic()
    while time.monotonic() - last_seen < IDLE_LIMIT:
        try:
            if sweep():
                last_seen = time.monotonic()
        except Exception as error:  # keep guarding through a bad sample
            log(f"guard error: {error!r}")
        time.sleep(INTERVAL)


def ensure() -> None:
    """Starts the guard in the background unless one holds the lock. Quick and silent: a hook runs it."""
    LOCK.parent.mkdir(parents=True, exist_ok=True)
    with open(LOCK, "a+") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except OSError:
            return  # running
        fcntl.flock(lock, fcntl.LOCK_UN)
    with open(LOG, "a") as errors:
        subprocess.Popen([sys.executable, "-I", str(Path(__file__).resolve()), "--watch"],
                         stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=errors,
                         start_new_session=True, close_fds=True)


if __name__ == "__main__":
    mode = sys.argv[1] if len(sys.argv) > 1 else ""
    if mode == "--once":
        n = sweep()
        print(f"{n} Starhop compiler(s) running")
    elif mode == "--watch":
        watch()
    else:
        try:
            ensure()
        except Exception:
            pass
        sys.exit(0)
