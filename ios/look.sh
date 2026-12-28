set -x
bin/cosmic cmd/ios/main.tl build || exit 1
D=$(xcrun simctl list devices available | grep "iPhone 17 (" | head -1 | grep -oE "[0-9A-F-]{36}")
xcrun simctl boot "$D"; xcrun simctl bootstatus "$D" >/dev/null
A=$(find o/ios/build -name cosmic.app -path "*iphonesimulator*" | head -1); ls -la "$A" "$A/parts"
xcrun simctl install "$D" "$A"
(xcrun simctl launch --console "$D" as.cosmic.app > console.txt 2>&1 &)
sleep 25
P=$(pgrep -f "cosmic.app/cosmic" | head -1); ps -o pid,%cpu,time,rss -p $P
sample $P 3 -file s.txt >/dev/null; cut -c1-170 s.txt | head -220
lsof -p $P | awk '{print $4,$5,$9}' | tail -60
echo CONSOLE; cut -c1-400 console.txt | tail -40
C=$(xcrun simctl get_app_container "$D" as.cosmic.app data); find "$C/Library/Application Support" | head -40
xcrun simctl io "$D" screenshot one.png; sips -Z 1000 -s format jpeg -s formatOptions 50 one.png --out one.jpg >/dev/null; echo "PICTURE look $(base64 -i one.jpg)"
