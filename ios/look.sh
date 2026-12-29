part=$1; set -x
crashes() { set +x; sleep 8; for f in ~/Library/Logs/DiagnosticReports/cosmic*.ips; do [ -f "$f" ] || continue; echo "CRASH $f"; tail -n +2 "$f" | jq -r '(.exception|tostring), (.termination|tostring), (.asi|tostring), (.usedImages as $i | (.lastExceptionBacktrace // [])[:40][] | "X \($i[.imageIndex].name) \(.symbol) +\(.symbolLocation)"), (.usedImages as $i | .threads[] | select(.triggered) | .frames[:60][] | "T \($i[.imageIndex].name) \(.symbol) +\(.symbolLocation) \(.sourceFile):\(.sourceLine)")' | cut -c1-400; done; set -x; }
if true; then bin/cosmic cmd/ios/main.tl test "$([ "$part" = sim ] && echo "iPhone 17" || xcrun simctl list devices available | grep iPad | head -1 | sed -E 's/^ *//; s/ \([0-9A-F-]{36}\).*//')"; e=$?; crashes; exit $e; fi
bin/cosmic cmd/ios/main.tl build || exit 1
find o/ios -name "cosmic.app" -maxdepth 7
D=$(xcrun simctl list devices available | grep "iPhone 17 (" | head -1 | grep -oE "[0-9A-F-]{36}")
xcrun simctl boot "$D"; xcrun simctl bootstatus "$D" >/dev/null; date; uptime
A=$(find o/ios -name "cosmic.app" -path "*iphonesimulator*" | head -1); xcrun simctl install "$D" "$A"; date
(xcrun simctl launch --console "$D" as.cosmic.app > console.txt 2>&1 &)
set +x; for i in $(seq 1 14); do sleep 10; date +%T; P=$(pgrep -f "cosmic.app/cosmic" | head -1); ps -o pid,%cpu,rss,time -p "${P:-0}" | tail -1; case $i in 2|5|8|11|14) xcrun simctl io "$D" screenshot s.png >/dev/null 2>&1; sips -Z 1000 -s format jpeg -s formatOptions 50 s.png --out s.jpg >/dev/null; echo "PICTURE direct$i $(base64 -i s.jpg)";; esac; [ -z "$P" ] && [ $i -gt 4 ] && break; done; set -x
crashes; cut -c1-400 console.txt | tail -60
