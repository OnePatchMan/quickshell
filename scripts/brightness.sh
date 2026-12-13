#!/usr/bin/env bash

TARGET_FILE="/tmp/quickshell_brightness_target"
LOCK_FILE="/tmp/quickshell_brightness_worker.lock"

# Standard backlight path (laptops / internal displays)
if [ -d /sys/class/backlight ] && [ -n "$(ls -A /sys/class/backlight 2>/dev/null)" ]; then
    if [ "$1" = "get" ]; then
        brightnessctl -m 2>/dev/null | head -n1 | cut -d, -f4 | tr -d '%'
    elif [ "$1" = "set" ]; then
        val="$2"
        [ -z "$val" ] && val=50
        [ "$val" -lt 5 ] && val=5
        [ "$val" -gt 100 ] && val=100
        brightnessctl s "${val}%" >/dev/null 2>&1
        echo "$val"
    fi
    exit 0
fi

# DDC/CI external monitor path
case "$1" in
    get)
        if [ -f "$TARGET_FILE" ]; then
            cat "$TARGET_FILE"
        else
            val=$(ddcutil getvcp 10 2>/dev/null | grep -o 'current value = *[0-9]*' | grep -o '[0-9]*')
            if [ -n "$val" ]; then
                echo "$val" > "$TARGET_FILE"
                echo "$val"
            else
                echo "50"
            fi
        fi
        ;;
    set)
        val="$2"
        [ -z "$val" ] && val=50
        [ "$val" -lt 5 ] && val=5
        [ "$val" -gt 100 ] && val=100
        echo "$val" > "$TARGET_FILE"
        echo "$val"

        # Worker process: flock ensures only ONE ddcutil runs at any given time.
        # If another command is already setting brightness, this worker exits immediately,
        # and the already-running worker will pick up the updated TARGET_FILE in its loop.
        (
            exec 200>"$LOCK_FILE"
            flock -n 200 || exit 0
            last_applied=""
            while true; do
                curr_target=$(cat "$TARGET_FILE" 2>/dev/null)
                [ -z "$curr_target" ] && break
                if [ "$curr_target" = "$last_applied" ]; then
                    break
                fi
                last_applied="$curr_target"
                ddcutil setvcp 10 "$curr_target" >/dev/null 2>&1
            done
        ) >/dev/null 2>&1 &
        disown
        ;;
    sync)
        val=$(ddcutil getvcp 10 2>/dev/null | grep -o 'current value = *[0-9]*' | grep -o '[0-9]*')
        if [ -n "$val" ]; then
            echo "$val" > "$TARGET_FILE"
            echo "$val"
        else
            cat "$TARGET_FILE" 2>/dev/null || echo "50"
        fi
        ;;
    *)
        echo "Usage: $0 {get|set <5-100>|sync}"
        ;;
esac
