#!/bin/bash
# Probe a page in the real system Chrome and print crossOriginIsolated.
# HTTPS is required: SAB/crossOriginIsolated only exist in a secure context.
CHROME="C:/Program Files/Google/Chrome/Application/chrome.exe"
URL="$1"
"$CHROME" --headless=new --disable-gpu --no-sandbox --enable-unsafe-swiftshader \
  --ignore-certificate-errors --virtual-time-budget=15000 --dump-dom "$URL" 2>/dev/null \
  | grep -A10 '<pre'
