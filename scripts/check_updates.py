#!/usr/bin/env python3
"""Check pending pacman and yay (AUR) package updates and output JSON."""

from concurrent.futures import ThreadPoolExecutor
import json
import os
import shutil
import subprocess
import time

CACHE_FILE = "/tmp/qs_updates.json"


def _parse_update_lines(stdout):
    items = []
    for raw in (stdout or "").splitlines():
        line = raw.strip()
        if not line or " -> " not in line:
            continue
        parts = line.split()
        if len(parts) >= 4:
            items.append(line)
    return items


def _check_pacman():
    if not shutil.which("checkupdates"):
        return False, []
    try:
        proc = subprocess.run(
            ["checkupdates", "--nocolor"],
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            text=True,
            timeout=45,
        )
        if proc.returncode == 0:
            return True, _parse_update_lines(proc.stdout)
        if proc.returncode == 2:
            return True, []
        return False, []
    except Exception:
        return False, []


def _check_yay():
    if not shutil.which("yay"):
        return False, []
    try:
        proc = subprocess.run(
            ["yay", "-Qua", "--color", "never"],
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            text=True,
            timeout=45,
        )
        if proc.returncode == 0:
            return True, _parse_update_lines(proc.stdout)
        return False, []
    except Exception:
        return False, []


def _load_cache():
    try:
        with open(CACHE_FILE, "r", encoding="utf-8") as fh:
            data = json.load(fh)
            if isinstance(data, dict):
                return data
    except Exception:
        pass
    return {}


def _write_cache(payload):
    try:
        tmp_path = CACHE_FILE + ".tmp"
        with open(tmp_path, "w", encoding="utf-8") as fh:
            json.dump(payload, fh, ensure_ascii=False)
        os.replace(tmp_path, CACHE_FILE)
    except Exception:
        pass


def main():
    prev = _load_cache()

    with ThreadPoolExecutor(max_workers=2) as pool:
        fut_pacman = pool.submit(_check_pacman)
        fut_yay = pool.submit(_check_yay)
        pacman_ok, pacman_list = fut_pacman.result()
        yay_ok, yay_list = fut_yay.result()

    if not pacman_ok and isinstance(prev.get("pacman_list"), list):
        pacman_list = prev["pacman_list"]
    if not yay_ok and isinstance(prev.get("yay_list"), list):
        yay_list = prev["yay_list"]

    payload = {
        "pacman": len(pacman_list),
        "yay": len(yay_list),
        "total": len(pacman_list) + len(yay_list),
        "pacman_list": pacman_list,
        "yay_list": yay_list,
        "pacman_ok": pacman_ok,
        "yay_ok": yay_ok,
        "ok": pacman_ok or yay_ok,
        "ts": int(time.time()),
    }

    if pacman_ok or yay_ok:
        _write_cache(payload)

    print(json.dumps(payload, ensure_ascii=False))


if __name__ == "__main__":
    main()
