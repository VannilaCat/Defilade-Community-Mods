import os
from pathlib import Path
import subprocess
import sys
import shutil
import tempfile
import heapq
from random import Random
from selectors import DefaultSelector, EVENT_READ
import socket
import struct
import threading
import time
from zipfile import ZipFile
root = Path(__file__).resolve().parents[3]
here = root / ".trainer-check" / "coop"
here.mkdir(parents=True, exist_ok=True)
count = int(sys.argv[1]) if len(sys.argv) > 1 else 1
version = sys.argv[2] if len(sys.argv) > 2 else ""
work = Path(tempfile.mkdtemp(prefix="run-", dir=here))
print(work, flush=True)
for pattern in ("Defilade.exe", "Defilade.pck", "*.dll", "icudt_godot.dat"):
    for path in root.glob(pattern):
        if version and path.name == "avrt.dll":
            continue
        try:
            os.link(path, work / path.name)
        except OSError:
            shutil.copyfile(path, work / path.name)
if version:
    release = Path(os.environ.get("DEFI_COOP_RELEASE_DIR", root / "整合包打包归档" / f"v{version}"))
    if os.environ.get("DEFI_COOP_ENGLISH"):
        archive = release / f"Defilade-Community-Mod-Pack-v{version}-English.zip"
        prefix = "Defilade Community Mod Pack/game/"
    else:
        archive = next(release.glob(f"*v{version}*四合一mod.zip"))
        prefix = "Defilade-整合mod/game/"
    with ZipFile(archive) as package:
        for name in package.namelist():
            if not name.startswith(prefix) or name.endswith("/"):
                continue
            target = work / name.removeprefix(prefix)
            assert target.resolve().is_relative_to(work)
            target.parent.mkdir(parents=True, exist_ok=True)
            # Replace any staging hard link before extracting packaged overrides.
            target.unlink(missing_ok=True)
            target.write_bytes(package.read(name))
else:
    for name in ("mods", "Defilade-zh-CN"):
        shutil.copytree(root / name, work / name)
if os.environ.get("DEFI_DROP_RECOVERY"):
    # In the isolated copy, suppress the ordinary catch-up fragments. Leave
    # the reliable fallback, native traffic, and other mod packets intact.
    recovery = work / "mods/defilade_lan/join_state.gd"
    source = recovery.read_text(encoding="utf-8")
    signature = "func _send(packet: StreamPeerBuffer, peer: int, control := false) -> void:\n"
    assert source.count(signature) == 1
    recovery.write_text(source.replace(signature, signature + (
        "\tif owner and packet.data_array[0] == PIECE:\n"
        "\t\tif not control:\n"
        "\t\t\treturn\n"
        "\t\tprint(\"RECOVERY281 reliable fragment\")\n"
    )), encoding="utf-8")
shutil.copytree(Path(__file__).parent / "probe", work / "mods/zz_coop_probe")
(work / "steam_appid.txt").write_text("5592220\n")
with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as available:
    available.bind(("127.0.0.1", 0))
    port = available.getsockname()[1]
relay_enabled = bool(os.environ.get("DEFI_COOP_WEAK"))
host_address = ("127.0.0.1", port)
relay_sockets = []
relay_stop = threading.Event()

def relay():
    rng = Random(int(os.environ.get("DEFI_SEED", "212064")))
    pending, sequence = [], 0
    clients = {}
    trace = (work / "transport.tsv").open("w", encoding="ascii")
    with trace, DefaultSelector() as selector:
        for sock in relay_sockets:
            selector.register(sock, EVENT_READ)
        while not relay_stop.is_set():
            now = time.monotonic()
            while pending and pending[0][0] <= now:
                _, _, sock, data, target = heapq.heappop(pending)
                sock.sendto(data, target)
            delay = min(0.02, max(0, pending[0][0] - now)) if pending else 0.02
            for key, _ in selector.select(delay):
                sock = key.fileobj
                try:
                    data, sender = sock.recvfrom(65535)
                except ConnectionResetError:
                    continue
                if sender == host_address:
                    target = clients.get(sock)
                elif sender[0] == "127.0.0.1":
                    if clients.setdefault(sock, sender) != sender:
                        continue
                    target = host_address
                else:
                    continue
                kept = target and rng.random() >= 0.015
                direction = "H" if sender == host_address else "C"
                if len(data) >= 8:
                    header = struct.unpack_from(">H", data)[0]
                    at = 4 if header & 0x8000 else 2
                    # ENet command headers only. Never store application payloads or peer addresses.
                    while not header & 0x4000 and at + 4 <= len(data):
                        kind, channel, seq = struct.unpack_from(">BBH", data, at)
                        kind &= 15
                        sizes = {1:8,2:48,3:44,4:8,5:4,6:6,7:8,8:24,9:8,10:12,11:16,12:24}
                        size = sizes.get(kind, 0)
                        if size == 0 or at+size > len(data): break
                        if kind in (6,7,8,9,12):
                            length = struct.unpack_from(">H",data,at+(4 if kind==6 else 6))[0]
                            if kind in (6,8): 
                                trace.write(f"{time.time_ns()//1000000} {relay_sockets.index(sock)+1} {direction} {channel} {seq} {kind} {length} {int(bool(kept))}\n")
                            size += length
                        at += size
                if kept:
                    sequence += 1
                    deadline = time.monotonic() + rng.uniform(0.040, 0.070)
                    heapq.heappush(pending, (deadline, sequence, sock, data, target))

if relay_enabled:
    for _ in range(count):
        sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        sock.setsockopt(socket.SOL_SOCKET, socket.SO_RCVBUF, 4*1024*1024)
        sock.bind(("127.0.0.1", 0))
        relay_sockets.append(sock)
    relay_thread = threading.Thread(target=relay, daemon=True)
    relay_thread.start()
procs = []
try:
    for i in range(count + 1):
        profile = work / f"profile-{i}"
        profile.mkdir()
        env = os.environ | {"APPDATA": str(profile), "LOCALAPPDATA": str(profile), "USERPROFILE": str(profile),
                            "DEFI_COOP_DIR": str(work), "DEFI_COOP_GUEST": str(i), "DEFI_COOP_COUNT": str(count),
                            "DEFI_COOP_PORT": str(port), "DEFI_COOP_VERSION": version,
                            "DEFI_COOP_RELAY": str(relay_sockets[i-1].getsockname()[1]) if relay_enabled and i else str(port)}
        with (work / f"output-{i}.log").open("wb") as out:
            display = ["--headless"]
            startup = None
            if os.environ.get("DEFI_FIELD273_RENDER"):
                display = ["--windowed", "--resolution", "960x640", "--position", "-6000,-6000"]
                startup = subprocess.STARTUPINFO()
                startup.dwFlags |= subprocess.STARTF_USESHOWWINDOW
                startup.wShowWindow = 0
            procs.append(subprocess.Popen([str(work / "Defilade.exe"), *display, "--audio-driver", "Dummy",
                                           "--log-file", str(work / f"godot-{i}.log")],
                                          cwd=work, env=env, stdout=out, stderr=subprocess.STDOUT,
                                          creationflags=subprocess.CREATE_NO_WINDOW, startupinfo=startup))
    if os.environ.get("DEFI_MAP_CYCLE"):
        result = procs[0].wait(timeout=150 + 250 * len(os.environ["DEFI_MAP_CYCLE"].split(",")))
    else:
        result = procs[0].wait(timeout=560 if os.environ.get("DEFI_PVE_LONG") else 345)
    for p in procs[1:]:
        if p.wait(timeout=28):
            result = 1
    print("Engine exit codes:", [p.returncode for p in procs], flush=True)
    if os.environ.get("DEFI_COOP_BENCH"):
        completed = (work / "bench-host.json").exists() and all(
            (work / f"bench-client-{i}.json").exists() for i in range(1, count + 1))
        result = 0 if completed else 1
    sys.exit(result)
finally:
    for p in procs:
        if p.poll() is None:
            p.terminate()
    if relay_enabled:
        relay_stop.set()
        relay_thread.join()
        for sock in relay_sockets:
            sock.close()
