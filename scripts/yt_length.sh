#!/bin/bash
URL="$1"
if [[ -z "$URL" ]]; then
    exit 0
fi

python3 -c "
import urllib.request, re, sys
try:
    url = sys.argv[1]
    req = urllib.request.Request(url, headers={'User-Agent': 'Mozilla/5.0 (X11; Linux x86_64)'})
    with urllib.request.urlopen(req, timeout=3) as resp:
        html = resp.read().decode('utf-8', errors='ignore')
        m = re.search(r'approxDurationMs[\"\\\']?\s*:\s*[\"\\\']?(\d+)', html)
        if m:
            sec = int(m.group(1)) // 1000
            if sec > 0:
                print(sec)
                sys.exit(0)
        m2 = re.search(r'lengthSeconds[\"\\\']?\s*:\s*[\"\\\']?(\d+)', html)
        if m2:
            sec2 = int(m2.group(1))
            if sec2 > 0:
                print(sec2)
                sys.exit(0)
except Exception:
    pass
" "$URL" 2>/dev/null
