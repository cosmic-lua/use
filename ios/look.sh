set -x
uptime; sysctl -n hw.ncpu hw.memsize
sed -i '' 's/{ "iOS Simulator", "iOS" }/{ "iOS Simulator" }/' cmd/ios/main.tl; bin/cosmic cmd/ios/main.tl build || exit 1
swift run -c release --package-path mac probe o/ios/parts 2>&1 | tail -60
sw_vers; uptime
D=$(xcrun simctl list devices available | grep "iPhone 17 (" | head -1 | grep -oE "[0-9A-F-]{36}")
xcrun simctl boot "$D"; xcrun simctl bootstatus "$D" >/dev/null; for i in 1 2 3 4 5 6; do date; uptime; sleep 5; done
A=$(find o/ios/build -name cosmic.app -path "*iphonesimulator*" | head -1); ls -la "$A" "$A/parts"
xcrun simctl install "$D" "$A"
(xcrun simctl launch --console "$D" as.cosmic.app > console.txt 2>&1 &)
for i in $(seq 1 60); do P=$(pgrep -f "cosmic.app/cosmic" | head -1); [ -n "$P" ] && break; sleep 1; done; date; ps aux | grep -i cosmic | grep -v grep | cut -c1-250
C=$(xcrun simctl get_app_container "$D" as.cosmic.app data)
set +x
for i in 1 2 3 4 5 6 7; do date; ps -o pid,%cpu,time,rss -p $P; ls -laR "$C/Library/Application Support/machine" | grep -v "^total" | head -30; sleep 8; [ $i = 2 ] || [ $i = 7 ] && sample $P 2 -file s$i.txt >/dev/null; done
for f in s2.txt s7.txt; do sed -n '/Call graph/,/Total number/p' $f | cut -c1-170 | head -260; done
echo CONSOLE; cut -c1-400 console.txt | tail -40
C=$(xcrun simctl get_app_container "$D" as.cosmic.app data); find "$C/Library/Application Support" | head -40
xcrun simctl io "$D" screenshot one.png; sips -Z 1000 -s format jpeg -s formatOptions 50 one.png --out one.jpg >/dev/null; echo "PICTURE look $(base64 -i one.jpg)"
