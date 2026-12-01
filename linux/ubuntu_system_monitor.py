#!/usr/bin/env python3
# Ubuntu 20.04+ System Monitor
import os, time, json, socket, datetime, platform, subprocess, urllib.request, urllib.error, logging

# ---------------- CONFIG ----------------
SERVER_URL = "https://smart.udfsoft.com/api/v1/devices/commands/INFO"
API_KEY = "xxxxxxxxxx"
DEVICE_ID = "xxxx-xxxx-xxxx-xxxx-xxxx"
PLATFORM = "linux"
INTERVAL_SECONDS = 60
REQUEST_TIMEOUT_SECONDS = 10
LOG_FILE = "/var/log/system-monitor/monitor.log"
LOG_PAYLOAD_JSON = False
# ---------------------------------------

os.makedirs(os.path.dirname(LOG_FILE), exist_ok=True)
logging.basicConfig(filename=LOG_FILE, level=logging.INFO,
                    format="%(asctime)s %(message)s", datefmt="%Y-%m-%d %H:%M:%S")

def read_file(path):
    try:
        with open(path, "r", encoding="utf-8") as f:
            return f.read().strip()
    except Exception:
        return None

def cpu_percent():
    def sample():
        line = read_file("/proc/stat")
        vals = [int(x) for x in line.split()[1:]]
        idle = vals[3] + (vals[4] if len(vals) > 4 else 0)
        return sum(vals), idle
    try:
        a_total, a_idle = sample()
        time.sleep(0.35)
        b_total, b_idle = sample()
        dt, di = b_total-a_total, b_idle-a_idle
        return round(100.0 * (dt-di) / dt, 2) if dt > 0 else 0
    except Exception:
        return None

def get_battery():
    found = []
    try:
        for name in os.listdir("/sys/class/power_supply"):
            p = "/sys/class/power_supply/" + name
            if read_file(p + "/type") == "Battery":
                found.append(p)
    except Exception:
        pass
    if not found:
        return {"present": False, "percent": None, "status": "unknown", "charging": None}
    percents, statuses = [], []
    for p in found:
        val = read_file(p + "/capacity")
        if val is not None:
            try: percents.append(int(val))
            except: pass
        s = (read_file(p + "/status") or "unknown").lower()
        statuses.append(s)
    percent = round(sum(percents)/len(percents)) if percents else None
    charging = any(s in ("charging", "full") for s in statuses)
    if any(s == "discharging" for s in statuses):
        status = "discharging"; charging = False
    elif any(s == "charging" for s in statuses):
        status = "charging"; charging = True
    elif any(s == "full" for s in statuses):
        status = "fully_charged"; charging = False
    elif any(s == "not charging" for s in statuses):
        status = "ac"; charging = False
    else:
        status = "unknown"; charging = None
    return {"present": True, "percent": percent, "status": status, "charging": charging}

def get_disks():
    disks = []
    try:
        out = subprocess.check_output(["df", "-P", "-B1", "-x", "tmpfs", "-x", "devtmpfs"],
                                     stderr=subprocess.DEVNULL, text=True)
        for line in out.splitlines()[1:]:
            parts = line.split()
            if len(parts) < 6: continue
            fs, size, used, avail, pct, mount = parts[:6]
            if not fs.startswith("/dev/"): continue
            total, free = int(size), int(avail)
            used_percent = round(100.0*(total-free)/total, 2) if total else 0
            disks.append({"drive": mount, "total_gb": round(total/1024**3,2),
                          "free_gb": round(free/1024**3,2), "used_percent": used_percent})
    except Exception:
        pass
    return disks

def get_ips():
    ips = []
    try:
        out = subprocess.check_output(["ip", "-o", "-4", "addr", "show"], text=True)
        for line in out.splitlines():
            parts = line.split()
            if "inet" in parts:
                ip = parts[parts.index("inet")+1].split("/")[0]
                if ip != "127.0.0.1" and ip not in ips: ips.append(ip)
    except Exception:
        pass
    return ips

def get_system_data():
    uptime = 0
    try: uptime = round(float(read_file("/proc/uptime").split()[0]))
    except Exception: pass
    os_name = platform.platform()
    os_build = platform.release()
    try:
        with open("/etc/os-release", encoding="utf-8") as f:
            for line in f:
                if line.startswith("PRETTY_NAME="):
                    os_name = line.split("=",1)[1].strip().strip('"'); break
    except Exception: pass
    mem = {}
    try:
        for line in open("/proc/meminfo", encoding="utf-8"):
            k, v = line.split(":",1)
            mem[k] = int(v.strip().split()[0])*1024
        total = mem.get("MemTotal",0)
        free = mem.get("MemAvailable",mem.get("MemFree",0))
        used = total-free
        total_mb, free_mb, used_mb = round(total/1024**2,2), round(free/1024**2,2), round(used/1024**2,2)
        ram_percent = round(100.0*used/total,2) if total else 0
    except Exception:
        total_mb=used_mb=free_mb=ram_percent=None
    return {
        "device": socket.gethostname(),
        "timestamp": datetime.datetime.now().astimezone().isoformat(timespec="seconds"),
        "os": {"name": os_name, "build": os_build},
        "uptime_seconds": uptime,
        "cpu": {"usage_percent": cpu_percent()},
        "ram": {"total_mb": total_mb, "used_mb": used_mb, "free_mb": free_mb, "usage_percent": ram_percent},
        "battery": get_battery(),
        "disks": get_disks(),
        "network": {"ip": get_ips()}
    }

def send_data(data):
    payload = json.dumps(data, ensure_ascii=False).encode("utf-8")
    req = urllib.request.Request(SERVER_URL, data=payload, method="POST",
        headers={"Content-Type":"application/json; charset=utf-8",
                 "X-API-Key":API_KEY, "X-DEVICE-ID":DEVICE_ID, "X-Platform":PLATFORM})
    with urllib.request.urlopen(req, timeout=REQUEST_TIMEOUT_SECONDS) as resp:
        return resp.status, len(payload), payload.decode("utf-8")

logging.info("Monitor started")
while True:
    try:
        data = get_system_data()
        status, size, payload = send_data(data)
        logging.info("Data sent successfully. HTTP %s (bytes: %s)%s",
                     status, size, (": "+payload if LOG_PAYLOAD_JSON else ""))
    except Exception as e:
        logging.error("ERROR: %s", str(e))
    time.sleep(INTERVAL_SECONDS)
