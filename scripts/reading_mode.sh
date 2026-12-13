#!/usr/bin/env bash

case "$1" in
    toggle)
        if pgrep -x wlsunset >/dev/null 2>&1; then
            pkill -x wlsunset 2>/dev/null
            echo "0"
        else
            nohup wlsunset -t 4000 -T 6500 -S 00:00 -s 00:00 >/dev/null 2>&1 &
            disown
            echo "1"
        fi
        ;;
    status)
        if pgrep -x wlsunset >/dev/null 2>&1; then
            echo "1"
        else
            echo "0"
        fi
        ;;
    on)
        if ! pgrep -x wlsunset >/dev/null 2>&1; then
            nohup wlsunset -t 4000 -T 6500 -S 00:00 -s 00:00 >/dev/null 2>&1 &
            disown
        fi
        echo "1"
        ;;
    off)
        pkill -x wlsunset 2>/dev/null
        echo "0"
        ;;
    *)
        echo "Usage: $0 {toggle|status|on|off}"
        ;;
esac
