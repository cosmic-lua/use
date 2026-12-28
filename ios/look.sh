part=$1; set -x
sysctl -n hw.ncpu hw.memsize hw.model; uptime
sed -i '' 's/{ "iOS Simulator", "iOS" }/{ "iOS Simulator" }/' cmd/ios/main.tl
watch() { # name seconds: prints the state of a process, then ends it
  set +x; for i in $(seq 1 $2); do P=$(pgrep -f "$1" | head -1); [ -n "$P" ] && { date +%T; ps -M -o pid,%cpu,rss -p $P | wc -l; ps -o pid,%cpu,rss,vsz,time -p $P | tail -1; sysctl -n vm.swapusage vm.loadavg; }; [ $i = 8 ] && (sample $P 1 -file s.txt >/dev/null 2>&1 &); sleep 2; done
  pkill -9 -f "$1"; sed -n '/Call graph/,/Total number/p' s.txt | cut -c1-150 | grep -vE "^ *[+! :|]* *[0-9]+ (start_wqthread|_pthread)" | head -200; set -x; }
if [ "$part" = probe ]; then
  bin/cosmic -e 'assert(true)'; mkdir -p o/ios/parts/boot/lib; cp -R static/home o/ios/parts/home; rm -rf o/ios/parts/home/tests; cp static/boot.tl o/ios/parts/boot/main.tl; cp static/home/lib/own.tl o/ios/parts/boot/lib/; cp o/ios/machine/cosmic.db o/ios/parts/; cp -R o/ios/machine/CosmicHost.xcframework mac/
  swift build -c release --package-path mac --product probe 2>&1 | tail -3
  (mac/.build/release/probe o/ios/parts > probe.txt 2>&1 &); watch "release/probe" 12; cut -c1-300 probe.txt | head -80; exit 0
fi
bin/cosmic cmd/ios/main.tl build || exit 1
D=$(xcrun simctl list devices available | grep "iPhone 17 (" | head -1 | grep -oE "[0-9A-F-]{36}")
xcrun simctl boot "$D"; xcrun simctl bootstatus "$D" >/dev/null; for i in 1 2 3 4; do date; uptime; sleep 5; done
xcrun simctl install "$D" o/ios/build/Build/Products/Release-iphonesimulator/cosmic.app; date
(xcrun simctl launch --console "$D" as.cosmic.app > console.txt 2>&1 &)
watch "cosmic.app/cosmic" 25
cut -c1-400 console.txt | tail -40
