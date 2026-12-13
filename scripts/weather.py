#!/usr/bin/env python3
"""Fetch current weather and short-term forecast via Open-Meteo and output JSON."""

from datetime import datetime
import json
import os
import time
import urllib.request

WEATHER_CACHE = "/tmp/qs_weather.json"
DEFAULT_GEO = {"lat": 42.9849, "lon": 47.5047, "city": "Махачкала"}

WMO_MAP = {
    0: ("Ясно", "\U000F0599", "\U000F0594"),              # 󰖙 / 󰖔
    1: ("Преим. ясно", "\U000F0595", "\U000F0F31"),       # 󰖕 / 󰼱
    2: ("Перем. облачность", "\U000F0595", "\U000F0F31"),
    3: ("Пасмурно", "\U000F0590", "\U000F0590"),          # 󰖐
    45: ("Туман", "\U000F0591", "\U000F0591"),            # 󰖑
    48: ("Изморозь", "\U000F0591", "\U000F0591"),
    51: ("Морось", "\U000F0597", "\U000F0597"),           # 󰖗
    53: ("Морось", "\U000F0597", "\U000F0597"),
    55: ("Сильная морось", "\U000F0597", "\U000F0597"),
    56: ("Ледяная морось", "\U000F067F", "\U000F067F"),   # 󰙿
    57: ("Ледяная морось", "\U000F067F", "\U000F067F"),
    61: ("Небольшой дождь", "\U000F0597", "\U000F0597"),
    63: ("Дождь", "\U000F0596", "\U000F0596"),            # 󰖖
    65: ("Ливень", "\U000F0596", "\U000F0596"),
    66: ("Ледяной дождь", "\U000F067F", "\U000F067F"),
    67: ("Ледяной дождь", "\U000F067F", "\U000F067F"),
    71: ("Небольшой снег", "\U000F0598", "\U000F0598"),  # 󰖘
    73: ("Снег", "\U000F0598", "\U000F0598"),
    75: ("Снегопад", "\U000F0598", "\U000F0598"),
    77: ("Снежная крупа", "\U000F0598", "\U000F0598"),
    80: ("Кратк. дождь", "\U000F0597", "\U000F0597"),
    81: ("Ливень", "\U000F0596", "\U000F0596"),
    82: ("Сильный ливень", "\U000F0596", "\U000F0596"),
    85: ("Снежный заряд", "\U000F0598", "\U000F0598"),
    86: ("Метель", "\U000F0598", "\U000F0598"),
    95: ("Гроза", "\U000F0593", "\U000F0593"),            # 󰖓
    96: ("Гроза с градом", "\U000F0593", "\U000F0593"),
    99: ("Сильная гроза", "\U000F0593", "\U000F0593"),
}


def _wmo_info(code, is_day=True):
    desc, day_ic, night_ic = WMO_MAP.get(int(code or 0), ("Погода", "\U000F0590", "\U000F0590"))
    return desc, (day_ic if is_day else night_ic)


def _http_json(url, timeout=6):
    req = urllib.request.Request(url, headers={"User-Agent": "quickshell-weather/1.0"})
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return json.loads(resp.read().decode("utf-8"))


def _read_json(path):
    try:
        with open(path, "r", encoding="utf-8") as fh:
            data = json.load(fh)
            if isinstance(data, dict):
                return data
    except Exception:
        pass
    return None


def _write_json(path, payload):
    try:
        tmp = path + ".tmp"
        with open(tmp, "w", encoding="utf-8") as fh:
            json.dump(payload, fh, ensure_ascii=False)
        os.replace(tmp, path)
    except Exception:
        pass


def _get_geo():
    return DEFAULT_GEO


def _fetch_weather(geo):
    lat = geo["lat"]
    lon = geo["lon"]
    url = (
        f"https://api.open-meteo.com/v1/forecast"
        f"?latitude={lat}&longitude={lon}"
        f"&current=temperature_2m,relative_humidity_2m,apparent_temperature,is_day,weather_code,wind_speed_10m"
        f"&hourly=temperature_2m,weather_code,is_day"
        f"&timezone=auto&forecast_days=2"
    )
    data = _http_json(url, timeout=7)
    cur = data.get("current", {})
    code = int(cur.get("weather_code", 0))
    is_day = bool(cur.get("is_day", 1))
    desc, icon = _wmo_info(code, is_day)

    forecast = []
    hourly = data.get("hourly", {})
    times = hourly.get("time", [])
    temps = hourly.get("temperature_2m", [])
    codes = hourly.get("weather_code", [])
    days = hourly.get("is_day", [])

    cur_time_str = cur.get("time", "")
    start_idx = 0
    if cur_time_str and len(times) > 0:
        cur_hour_prefix = cur_time_str[:13]
        for idx, t in enumerate(times):
            if str(t).startswith(cur_hour_prefix):
                start_idx = idx
                break

    for offset in (3, 6, 9, 12):
        idx = start_idx + offset
        if idx < len(times) and idx < len(temps) and idx < len(codes):
            t_str = str(times[idx])
            hhmm = t_str[11:16] if len(t_str) >= 16 else t_str
            h_is_day = bool(days[idx]) if idx < len(days) else True
            _, h_icon = _wmo_info(codes[idx], h_is_day)
            forecast.append({
                "time": hhmm,
                "temp": round(float(temps[idx])),
                "code": int(codes[idx]),
                "icon": h_icon,
            })

    return {
        "ok": True,
        "stale": False,
        "city": geo.get("city") or "Локация",
        "temp": round(float(cur.get("temperature_2m", 0))),
        "feels_like": round(float(cur.get("apparent_temperature", 0))),
        "humidity": round(float(cur.get("relative_humidity_2m", 0))),
        "wind": round(float(cur.get("wind_speed_10m", 0))),
        "code": code,
        "desc": desc,
        "icon": icon,
        "is_day": is_day,
        "forecast": forecast,
        "updated_at": datetime.now().strftime("%H:%M"),
        "ts": int(time.time()),
    }


def main():
    prev = _read_json(WEATHER_CACHE)
    geo = _get_geo()
    if geo:
        try:
            payload = _fetch_weather(geo)
            _write_json(WEATHER_CACHE, payload)
            print(json.dumps(payload, ensure_ascii=False))
            return
        except Exception:
            pass

    if prev and prev.get("ok") and prev.get("city") == DEFAULT_GEO["city"]:
        stale_payload = dict(prev)
        stale_payload["stale"] = True
        print(json.dumps(stale_payload, ensure_ascii=False))
        return

    print(json.dumps({
        "ok": False,
        "stale": False,
        "city": "",
        "temp": 0,
        "feels_like": 0,
        "humidity": 0,
        "wind": 0,
        "code": 0,
        "desc": "Нет данных",
        "icon": "\U000F0590",
        "is_day": True,
        "forecast": [],
        "updated_at": "",
        "ts": int(time.time()),
    }, ensure_ascii=False))


if __name__ == "__main__":
    main()
