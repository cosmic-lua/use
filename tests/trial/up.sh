set -e
mkdir -p /tmp/w/hs; curl -sSfL -o /tmp/w/headscale https://github.com/juanfont/headscale/releases/download/v0.29.8/headscale_0.29.8_darwin_arm64; chmod +x /tmp/w/headscale
cp tests/trial/config.yaml /tmp/w/hs/; cd /tmp/w
nohup ./headscale serve -c hs/config.yaml > hs/log 2>&1 &
sleep 4; ./headscale -c hs/config.yaml users create will
./headscale -c hs/config.yaml preauthkeys create --user 1 --reusable --expiration 24h 2>&1 | tail -1 > key
curl -s 'http://127.0.0.1:8080/key?v=151' > ckey
echo "up name=mac server=http://127.0.0.1:8080 serverkey=$(sed 's/.*"publicKey":"\([^"]*\).*/\1/' ckey) authkey=$(cat key)" > line
cd - ; nohup bin/cosmic tests/trial/peer.tl > /tmp/w/peer.log 2>&1 &
sleep 15; cat /tmp/w/peer.log
