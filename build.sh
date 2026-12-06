#!/bin/sh
set -eu

cd "$(dirname "$0")"
app="build/Internet Ping.app"

mkdir -p "$app/Contents/MacOS"
cp Info.plist "$app/Contents/Info.plist"
CLANG_MODULE_CACHE_PATH="$PWD/build/module-cache" xcrun swiftc \
    -module-cache-path "$PWD/build/module-cache" -O main.swift LatencyChartView.swift PingIntervalView.swift PingHealth.swift AdaptivePing.swift \
    -o "$app/Contents/MacOS/InternetPing"
codesign --force --sign - "$app"
