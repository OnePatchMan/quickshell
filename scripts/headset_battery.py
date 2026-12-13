#!/usr/bin/env python3
"""Query connected headset battery percentage as a single JSON line."""

import json
import logging
import os
import time

logging.disable(logging.CRITICAL)

CACHE_FILE = "/tmp/qs_headset_battery.json"


def _is_headset(kind, name):
    kind_str = str(kind or "").lower()
    name_str = str(name or "").lower()
    if kind_str in ("headset", "headphones", "otheraudio"):
        return True
    return any(tok in name_str for tok in ("headset", "headphone", "g733", "g535", "g435", "pro x"))


def _format_logitech_battery(name, bat):
    from logitech_receiver.common import BatteryStatus

    if bat is None or bat.level is None:
        return None

    level = max(0, min(100, int(bat.level)))
    status = bat.status
    charging = status in (
        BatteryStatus.RECHARGING,
        BatteryStatus.SLOW_RECHARGE,
        BatteryStatus.ALMOST_FULL,
    )
    full = status == BatteryStatus.FULL

    if full:
        status_str = "full"
    elif charging:
        status_str = "charging"
    elif status == BatteryStatus.DISCHARGING:
        status_str = "discharging"
    else:
        status_str = "unknown"

    payload = {
        "available": True,
        "name": name or "Headset",
        "level": level,
        "charging": charging,
        "full": full,
        "status": status_str,
    }
    if getattr(bat, "voltage", None):
        payload["voltage"] = int(bat.voltage)
    return payload


def _read_logitech_once():
    try:
        from logitech_receiver import base, device, receiver
    except Exception:
        return None

    try:
        entries = list(base.receivers_and_devices())
    except Exception:
        return None

    for info in entries:
        try:
            if info.isDevice:
                if getattr(info, "centurion", False):
                    dev = device.create_centurion_receiver(base, info)
                    if dev is not None:
                        dev.notify_devices()
                    else:
                        dev = device.create_device(base, info)
                else:
                    dev = device.create_device(base, info)

                if dev is None or not dev.ping():
                    continue
                if not _is_headset(dev.kind, dev.name):
                    continue

                res = _format_logitech_battery(dev.name, dev.battery())
                if res:
                    return res
            else:
                rec = receiver.create_receiver(base, info)
                if rec is None:
                    continue
                count = rec.count()
                if not count:
                    continue
                for dev in rec:
                    count -= 1
                    if dev is not None and dev.online and _is_headset(dev.kind, dev.name):
                        res = _format_logitech_battery(dev.name, dev.battery())
                        if res:
                            return res
                    if count <= 0:
                        break
        except Exception:
            continue

    return None


def _query_logitech():
    for attempt in range(2):
        res = _read_logitech_once()
        if res is not None:
            return res
        if attempt == 0:
            time.sleep(0.15)
    return None


def _read_text(path):
    try:
        with open(path, "r", encoding="utf-8") as fh:
            return fh.read().strip()
    except Exception:
        return ""


def _query_sysfs():
    base_dir = "/sys/class/power_supply"
    if not os.path.isdir(base_dir):
        return None

    for entry in sorted(os.listdir(base_dir)):
        path = os.path.join(base_dir, entry)
        if _read_text(os.path.join(path, "scope")).lower() != "device":
            continue
        model = _read_text(os.path.join(path, "model_name")) or entry
        if not _is_headset("", model):
            continue
        cap_raw = _read_text(os.path.join(path, "capacity"))
        if not cap_raw.isdigit():
            continue
        status_raw = _read_text(os.path.join(path, "status")).lower()
        return {
            "available": True,
            "name": model,
            "level": max(0, min(100, int(cap_raw))),
            "charging": status_raw == "charging",
            "full": status_raw == "full",
            "status": status_raw or "unknown",
        }
    return None


def _write_cache(payload):
    try:
        cached = dict(payload)
        cached["ts"] = int(time.time())
        tmp_path = CACHE_FILE + ".tmp"
        with open(tmp_path, "w", encoding="utf-8") as fh:
            json.dump(cached, fh, ensure_ascii=False)
        os.replace(tmp_path, CACHE_FILE)
    except Exception:
        pass


def main():
    result = _query_logitech() or _query_sysfs() or {"available": False}
    if result.get("available"):
        _write_cache(result)
    print(json.dumps(result, ensure_ascii=False))


if __name__ == "__main__":
    main()
