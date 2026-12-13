#!/usr/bin/env python3
"""Collect detailed system telemetry (CPU, per-core, RAM, Swap, GPU, Disk, Net, Temps, Top procs) as JSON."""

import glob
import json
import os
import subprocess
import time

STAT_FILE = "/tmp/qs_sysinfo_state.json"


def _read_text(path):
    try:
        with open(path, "r", encoding="utf-8") as fh:
            return fh.read().strip()
    except Exception:
        return ""


def _read_prev_state():
    try:
        with open(STAT_FILE, "r", encoding="utf-8") as fh:
            data = json.load(fh)
            if isinstance(data, dict):
                return data
    except Exception:
        pass
    return {}


def _write_state(state):
    try:
        tmp = STAT_FILE + ".tmp"
        with open(tmp, "w", encoding="utf-8") as fh:
            json.dump(state, fh)
        os.replace(tmp, STAT_FILE)
    except Exception:
        pass


def _cpu_stats(prev_cpu):
    total_pct = 0
    cores = []
    cur_map = {}

    try:
        with open("/proc/stat", "r", encoding="utf-8") as fh:
            for line in fh:
                if not line.startswith("cpu"):
                    break
                parts = line.split()
                key = parts[0]
                nums = [int(x) for x in parts[1:9]]
                while len(nums) < 8:
                    nums.append(0)
                total = sum(nums)
                idle = nums[3] + nums[4]
                cur_map[key] = [total, idle]

                prev = prev_cpu.get(key)
                pct = 0
                if prev and len(prev) == 2:
                    dt = total - prev[0]
                    didl = idle - prev[1]
                    if dt > 0:
                        pct = max(0, min(100, int((100 * (dt - didl)) / dt)))

                if key == "cpu":
                    total_pct = pct
                else:
                    cores.append(pct)
    except Exception:
        pass

    return total_pct, cores, cur_map


def _cpu_freq_ghz():
    freqs = glob.glob("/sys/devices/system/cpu/cpu[0-9]*/cpufreq/scaling_cur_freq")
    vals = []
    for p in freqs:
        raw = _read_text(p)
        if raw.isdigit():
            vals.append(int(raw) / 1_000_000.0)
    if vals:
        return f"{sum(vals) / len(vals):.2f}"

    try:
        with open("/proc/cpuinfo", "r", encoding="utf-8") as fh:
            mhz = []
            for line in fh:
                if line.startswith("cpu MHz"):
                    mhz.append(float(line.split(":", 1)[1].strip()))
            if mhz:
                return f"{(sum(mhz) / len(mhz)) / 1000.0:.2f}"
    except Exception:
        pass
    return "0.00"


def _mem_stats():
    info = {}
    try:
        with open("/proc/meminfo", "r", encoding="utf-8") as fh:
            for line in fh:
                if ":" not in line:
                    continue
                k, rest = line.split(":", 1)
                val = rest.strip().split()[0]
                if val.isdigit():
                    info[k] = int(val)
    except Exception:
        pass

    mem_total = info.get("MemTotal", 0)
    mem_avail = info.get("MemAvailable", 0)
    mem_used = max(0, mem_total - mem_avail)
    mem_pct = int((100 * mem_used) / mem_total) if mem_total > 0 else 0

    swap_total = info.get("SwapTotal", 0)
    swap_free = info.get("SwapFree", 0)
    swap_used = max(0, swap_total - swap_free)
    swap_pct = int((100 * swap_used) / swap_total) if swap_total > 0 else 0

    kib_to_gb = 1048576.0
    return {
        "ram": mem_pct,
        "ram_used": f"{mem_used / kib_to_gb:.1f}",
        "ram_total": f"{mem_total / kib_to_gb:.1f}",
        "mem_total_kb": mem_total,
        "swap": swap_pct,
        "swap_used": f"{swap_used / kib_to_gb:.1f}",
        "swap_total": f"{swap_total / kib_to_gb:.1f}",
    }


def _gpu_usage(prev_gpu, prev_ts, now_ts):
    target_path = None
    for path in sorted(glob.glob("/sys/class/drm/card*/device/gpu_busy_percent")):
        if os.path.isfile(path):
            target_path = path
            break
    if not target_path:
        return 0, 0.0

    samples = []
    for i in range(6):
        raw = _read_text(target_path)
        if raw.isdigit():
            samples.append(max(0, min(100, int(raw))))
        if i < 5:
            time.sleep(0.015)

    if not samples:
        return 0, 0.0

    raw_avg = sum(samples) / len(samples)
    dt = now_ts - prev_ts if prev_ts > 0 else 0.0
    if prev_gpu is not None and 0 < dt < 5.0:
        ema = 0.50 * raw_avg + 0.50 * float(prev_gpu)
    else:
        ema = raw_avg

    return max(0, min(100, round(ema))), ema


def _temps():
    cpu_t = 0
    gpu_t = 0
    nvme_t = 0
    mb_t = 0

    for h in sorted(glob.glob("/sys/class/hwmon/hwmon*")):
        name = _read_text(os.path.join(h, "name")).lower()
        raw = _read_text(os.path.join(h, "temp1_input"))
        if not raw.lstrip("-").isdigit():
            continue
        t = int(raw) // 1000
        if t <= 0:
            continue
        if name in ("coretemp", "k10temp", "zenpower"):
            cpu_t = t
        elif name in ("amdgpu", "nouveau") or name.startswith("nvidia"):
            gpu_t = t
        elif name == "nvme":
            nvme_t = t
        elif name == "acpitz":
            mb_t = t

    if cpu_t == 0:
        raw = _read_text("/sys/class/thermal/thermal_zone0/temp")
        if raw.lstrip("-").isdigit():
            cpu_t = max(0, int(raw) // 1000)

    return cpu_t, gpu_t, nvme_t, mb_t


def _disk_root():
    try:
        st = os.statvfs("/")
        total = st.f_blocks * st.f_frsize
        avail = st.f_bavail * st.f_frsize
        used = max(0, total - avail)
        pct = int((100 * used) / total) if total > 0 else 0
        gb = 1073741824.0
        return pct, f"{used / gb:.0f}", f"{total / gb:.0f}"
    except Exception:
        return 0, "0", "0"


def _net_rates(prev_net, prev_ts, now_ts):
    rx_bytes = 0
    tx_bytes = 0
    try:
        with open("/proc/net/dev", "r", encoding="utf-8") as fh:
            for line in fh.readlines()[2:]:
                if ":" not in line:
                    continue
                iface, rest = line.split(":", 1)
                iface = iface.strip()
                if iface == "lo" or iface.startswith("veth") or iface.startswith("docker"):
                    continue
                cols = rest.split()
                if len(cols) >= 10:
                    rx_bytes += int(cols[0])
                    tx_bytes += int(cols[8])
    except Exception:
        pass

    rx_kbps = 0.0
    tx_kbps = 0.0
    dt = now_ts - prev_ts if prev_ts > 0 else 0.0
    if dt > 0.1 and prev_net:
        drx = max(0, rx_bytes - prev_net.get("rx", rx_bytes))
        dtx = max(0, tx_bytes - prev_net.get("tx", tx_bytes))
        rx_kbps = (drx / dt) / 1024.0
        tx_kbps = (dtx / dt) / 1024.0

    return rx_kbps, tx_kbps, {"rx": rx_bytes, "tx": tx_bytes}


def _fmt_rate(kbps):
    if kbps >= 1024.0:
        return f"{kbps / 1024.0:.1f} MB/s"
    return f"{kbps:.0f} KB/s"


def _top_procs(prev_procs, prev_total_cpu, cur_total_cpu, mem_total_kb):
    dt = max(0, cur_total_cpu - prev_total_cpu) if prev_total_cpu > 0 else 0
    self_pids = {os.getpid(), os.getppid()}
    page_kb = os.sysconf("SC_PAGE_SIZE") / 1024.0
    cur_procs = {}
    agg = {}

    for entry in os.listdir("/proc"):
        if not entry.isdigit():
            continue
        pid = int(entry)
        if pid in self_pids:
            continue
        try:
            with open(f"/proc/{pid}/stat", "r", encoding="utf-8", errors="ignore") as fh:
                s = fh.read()
            lp = s.find("(")
            rp = s.rfind(")")
            if lp == -1 or rp == -1:
                continue
            comm = s[lp + 1 : rp]
            rest = s[rp + 2 :].split()
            if len(rest) <= 21:
                continue
            ticks = int(rest[11]) + int(rest[12])
            rss_kb = int(rest[21]) * page_kb
            cur_procs[entry] = ticks

            if dt > 0 and entry in prev_procs:
                dp = max(0, ticks - prev_procs[entry])
                cpu_p = (100.0 * dp) / dt
                mem_p = (100.0 * rss_kb) / mem_total_kb if mem_total_kb > 0 else 0.0
                if comm not in agg:
                    agg[comm] = [0.0, 0.0]
                agg[comm][0] += cpu_p
                agg[comm][1] += mem_p
        except Exception:
            continue

    if agg:
        top = sorted(agg.items(), key=lambda kv: kv[1][0], reverse=True)[:3]
        return [
            {"name": k, "cpu": f"{v[0]:.1f}", "mem": f"{v[1]:.1f}"}
            for k, v in top
        ], cur_procs

    # На самом первом запуске (до накопления дельты) берём ps без своего PID
    procs = []
    try:
        res = subprocess.run(
            ["ps", "-eo", "pid=,comm=,%cpu=,%mem=", "--sort=-%cpu"],
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            text=True,
            timeout=2,
        )
        for line in res.stdout.splitlines():
            parts = line.split()
            if len(parts) < 4:
                continue
            if not parts[0].isdigit() or int(parts[0]) in self_pids:
                continue
            name = " ".join(parts[1:-2])
            if name in ("ps", "sysinfo.py", "sysinfo.sh"):
                continue
            procs.append({"name": name, "cpu": parts[-2], "mem": parts[-1]})
            if len(procs) >= 3:
                break
    except Exception:
        pass
    return procs, cur_procs


def _system_battery():
    base_dir = "/sys/class/power_supply"
    if not os.path.isdir(base_dir):
        return {"available": False, "level": 0, "charging": False}
    for entry in sorted(os.listdir(base_dir)):
        if not entry.startswith("BAT"):
            continue
        path = os.path.join(base_dir, entry)
        cap = _read_text(os.path.join(path, "capacity"))
        if cap.isdigit():
            st = _read_text(os.path.join(path, "status")).lower()
            return {
                "available": True,
                "level": max(0, min(100, int(cap))),
                "charging": st == "charging",
            }
    return {"available": False, "level": 0, "charging": False}


def main():
    now_ts = time.time()
    prev = _read_prev_state()

    cpu_pct, cpu_cores, cur_cpu = _cpu_stats(prev.get("cpu", {}))
    mem = _mem_stats()
    gpu_pct, gpu_ema = _gpu_usage(prev.get("gpu_ema"), prev.get("ts", 0.0), now_ts)
    cpu_t, gpu_t, nvme_t, mb_t = _temps()
    disk_pct, disk_used, disk_total = _disk_root()
    rx_kbps, tx_kbps, cur_net = _net_rates(prev.get("net", {}), prev.get("ts", 0.0), now_ts)
    prev_total_cpu = prev.get("cpu", {}).get("cpu", [0])[0]
    cur_total_cpu = cur_cpu.get("cpu", [0])[0]
    top_procs, cur_procs = _top_procs(prev.get("procs", {}), prev_total_cpu, cur_total_cpu, mem["mem_total_kb"])

    _write_state({"cpu": cur_cpu, "net": cur_net, "procs": cur_procs, "gpu_ema": gpu_ema, "ts": now_ts})

    load_parts = _read_text("/proc/loadavg").split()
    load_avg = " ".join(load_parts[:3]) if len(load_parts) >= 3 else "0.00 0.00 0.00"

    up_raw = _read_text("/proc/uptime").split()
    up_sec = int(float(up_raw[0])) if up_raw else 0
    up_h = up_sec // 3600
    up_m = (up_sec % 3600) // 60

    payload = {
        "cpu": cpu_pct,
        "cpu_cores": cpu_cores,
        "cpu_freq": _cpu_freq_ghz(),
        "load_avg": load_avg,
        "ram": mem["ram"],
        "ram_used": mem["ram_used"],
        "ram_total": mem["ram_total"],
        "swap": mem["swap"],
        "swap_used": mem["swap_used"],
        "swap_total": mem["swap_total"],
        "gpu": gpu_pct,
        "cpu_temp": cpu_t,
        "gpu_temp": gpu_t,
        "nvme_temp": nvme_t,
        "mb_temp": mb_t,
        "disk": disk_pct,
        "disk_used": disk_used,
        "disk_total": disk_total,
        "net_rx": _fmt_rate(rx_kbps),
        "net_tx": _fmt_rate(tx_kbps),
        "top_procs": top_procs,
        "battery": _system_battery(),
        "uptime": f"{up_h} ч {up_m} мин",
    }
    print(json.dumps(payload, ensure_ascii=False))


if __name__ == "__main__":
    main()
