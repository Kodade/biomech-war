"""Local M2 Air acceptance checks. Record no account data or process names."""
import ctypes
import json
import os
import re
import subprocess as sp
import time


def read(*cmd):
    return sp.check_output(cmd, text=True, timeout=5)


def hardware():
    model = read("sysctl", "-n", "hw.model").strip()
    chip = read("sysctl", "-n", "machdep.cpu.brand_string").strip()
    if chip != "Apple M2" or model not in ("Mac14,2", "Mac14,15"):
        raise SystemExit("Acceptance requires an M2 MacBook Air")
    return model


def guard(pool=None):
    # During sampling, overlap independent OS queries. Await all three
    # before accepting a reading. Preflight needs no worker threads.
    if pool:
        power_read = pool.submit(read, "pmset", "-g", "batt")
        session_read = pool.submit(read, "ioreg", "-l", "-d1")
    hid = int(re.search(r'"HIDIdleTime" = (\d+)', read("ioreg", "-r", "-c", "IOHIDSystem"))[1]) / 1e9
    if hid < 30:
        raise SystemExit(f"Stop: HID idle {hid:.2f}s")
    power = power_read.result() if pool else read("pmset", "-g", "batt")
    if "AC Power" not in power.splitlines()[0]:
        raise SystemExit("Stop: battery")
    session = session_read.result() if pool else read("ioreg", "-l", "-d1")
    if ('kCGSessionLoginDoneKey"=Yes' not in session or 'CGSSessionScreenIsLocked"=Yes' in session
            or os.stat("/dev/console").st_uid != os.getuid()):
        raise SystemExit("Stop: console unavailable")
    cg = ctypes.CDLL("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics")
    main = cg.CGMainDisplayID()
    if (not main or not cg.CGDisplayIsBuiltin(main) or cg.CGDisplayIsAsleep(main)
            or not cg.CGDisplayIsActive(main)):
        raise SystemExit("Stop: display unavailable")
    return hid


def check_thermal(thermal):
    limits = re.findall(r"(?:CPU|GPU)_(?:Speed|Scheduler)_Limit\s*=\s*(\d+)", thermal)
    if not thermal.strip() or any(limit != "100" for limit in limits):
        raise ValueError("Review thermal state before retrying")


def record(out, name, phase):
    idle = guard()
    thermal = read("pmset", "-g", "therm").strip()
    cpu = sorted(map(float, read("ps", "-A", "-o", "pcpu=").split()), reverse=True)
    state = dict(name=name, phase=phase, time=time.time(), idle=idle,
                 thermal=thermal, top_cpu=cpu[:10], total_cpu=sum(cpu))
    with (out / "conditions.jsonl").open("a") as stream:
        print(json.dumps(state), file=stream)
    check_thermal(thermal)
