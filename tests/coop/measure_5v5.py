"""Run fixed-camera Windows 5v5 benchmarks against local packaged versions.

Usage: python measure_5v5.py 2.76 2.77
       python measure_5v5.py --paired 2.78
Results are JSON lines. Each run uses an isolated profile and a loopback lobby.
"""
from pathlib import Path
import ctypes
from ctypes import wintypes
import json
import os
import subprocess
import sys
import time

kernel = ctypes.WinDLL("kernel32", use_last_error=True)
kernel.OpenProcess.argtypes = [wintypes.DWORD, wintypes.BOOL, wintypes.DWORD]
kernel.OpenProcess.restype = wintypes.HANDLE
kernel.GetProcessTimes.argtypes = [wintypes.HANDLE] + [ctypes.POINTER(ctypes.c_ulonglong)] * 4
kernel.CloseHandle.argtypes = [wintypes.HANDLE]
class ThreadEntry(ctypes.Structure):
    _fields_ = [(k, wintypes.DWORD) for k in ("size","usage","thread","owner","base_prio","delta_prio","flags")]

kernel.CreateToolhelp32Snapshot.argtypes = [wintypes.DWORD, wintypes.DWORD]
kernel.CreateToolhelp32Snapshot.restype = wintypes.HANDLE
kernel.OpenThread.argtypes = [wintypes.DWORD,wintypes.BOOL,wintypes.DWORD]
kernel.OpenThread.restype = wintypes.HANDLE
for fn in (kernel.Thread32First,kernel.Thread32Next):
    fn.argtypes = [wintypes.HANDLE,ctypes.POINTER(ThreadEntry)]
kernel.GetThreadTimes.argtypes = kernel.GetProcessTimes.argtypes

def thread_times(pid):
    snapshot = kernel.CreateToolhelp32Snapshot(4, 0)
    if snapshot in (None, ctypes.c_void_p(-1).value):
        return {}
    result = {}
    try:
        e = ThreadEntry()
        e.size = ctypes.sizeof(e)
        ok = kernel.Thread32First(snapshot, ctypes.byref(e))
        while ok:
            if e.owner == pid:
                th = kernel.OpenThread(0x0800,False,e.thread)
                if th:
                    try:
                        t = [ctypes.c_ulonglong() for _ in range(4)]
                        if kernel.GetThreadTimes(th,*(ctypes.byref(v) for v in t)):
                            result[(e.thread,t[0].value)] = (t[2].value+t[3].value)*1e-7
                    finally:
                        kernel.CloseHandle(th)
            e.size = ctypes.sizeof(e)
            ok = kernel.Thread32Next(snapshot, ctypes.byref(e))
    finally:
        kernel.CloseHandle(snapshot)
    return result

def cpu_seconds(handle):
    times = [ctypes.c_ulonglong() for _ in range(4)]
    if not kernel.GetProcessTimes(handle, *(ctypes.byref(t) for t in times)):
        raise ctypes.WinError(ctypes.get_last_error())
    return (times[2].value + times[3].value) * 1e-7

if len(sys.argv) < 2:
    sys.exit("Supply one or more local release numbers, for example 2.76 2.77")

args = sys.argv[1:]
paired = "--paired" in args
if paired:
    args.remove("--paired")
    if not args:
        sys.exit("--paired needs a release number")

for version in args:
    env = dict(os.environ, DEFI_PERF274="1", DEFI_PERF_BATTLE="1", DEFI_PERF_LANES="1",
               DEFI_FIELD273_RENDER="1", DEFI_PERF_UNCAPPED="1", DEFI_MEASURE_CPU="1")
    cmd = [sys.executable, "-X", "utf8", str(Path(__file__).resolve().with_name("run.py")), "0", version]
    if paired:
        env.update(DEFI_PAIR278="1", DEFI_CLOCK_ROOM="1")
        out = subprocess.run(cmd, env=env, stdout=subprocess.PIPE, encoding="utf8", check=True)
        folder = Path(out.stdout.splitlines()[0])
        lines = (folder/"output-0.log").read_text("utf8",errors="replace").splitlines()
        samples = [json.loads(line[8:]) for line in lines if line.startswith("PAIR278 ")]
        if any("SCRIPT ERROR" in line for line in lines) or [s["enabled"] for s in samples] != [False,True,True,False]:
            raise RuntimeError("Incomplete paired run in "+str(folder))
        print(json.dumps({"version":version,"run":folder.name,"samples":samples}))
        continue
    process = subprocess.Popen(cmd, stdout=subprocess.PIPE, text=True, encoding="utf8", env=env)
    folder = Path(process.stdout.readline().strip())
    print(version, folder.name, flush=True)
    start = folder / "perf-start"
    while not start.exists() and process.poll() is None:
        time.sleep(0.1)
    if not start.is_file():
        raise RuntimeError("No sample in " + str(folder))
    pid = int(start.read_text())
    handle = kernel.OpenProcess(0x1000, False, pid)
    if not handle:
        raise ctypes.WinError(ctypes.get_last_error())
    try:
        first = thread_times(pid)
        before, clock = cpu_seconds(handle), time.perf_counter()
        while not (folder / "perf-end").exists() and process.poll() is None:
            time.sleep(0.1)
        elapsed = time.perf_counter() - clock
        cores = (cpu_seconds(handle) - before) / elapsed
        last = thread_times(pid)
        occupied = sorted(((last[k]-first[k])/elapsed for k in first.keys() & last.keys()),reverse=True)
    finally:
        kernel.CloseHandle(handle)
    if process.wait() != 0:
        raise RuntimeError("Game failed in " + str(folder))
    log = (folder / "output-0.log").read_text("utf8", errors="replace")
    assert "SCRIPT ERROR" not in log and "26 个原版脚本" in log
    result = json.loads(next(s[8:] for s in log.splitlines() if s.startswith("PERF274 ")))
    result.update(top_thread_core_pct=[round(100*x,1) for x in occupied[:8]], cpu_cores=round(cores,2), logical_cpus=os.cpu_count(), run=folder.name)
    print(json.dumps(result, ensure_ascii=False), flush=True)
