#!/bin/sh

set -e

if [ ! -f server.crt ] || [ ! -f server.key ]; then
	echo "[*] generating server crts"

  openssl ecparam -name prime256v1 -genkey -noout -out server.key
  openssl req -new -x509 -key server.key -out server.crt -days 365 \ 
	  -subj "/CN=modbus-plc" -addext "subjectAltName=IP:127.0.0.1"
fi

echo "[*] compiling binaries"

gcc modbus_server.c -o modbus_server $(pkg-config --cflags --libs libmodbus)
gcc modbus_client.c -o modbus_client $(pkg-config --cflags --libs libmodbus)
gcc tlsgw.c -o tlsgw -lssl -lcrypto

printf '\n[*] Modbus TCP (1502)\n'

tcpdump -i lo -w plain.pcap 'tcp port 1502' 2>/dev/null & TC=$!
sleep 1

./modbus_server & SRV=$!
sleep 1

./modbus_client 1502
sleep 1

kill $SRV $TC 2>/dev/null || true
kill -INT "$TC" 2>/dev/null || true
wait "$TC" || true


printf '\n[*] Modbus over TLS (2502)\n'

tcpdump -i lo -w tls.pcap 'tcp port 2502' 2>/dev/null & TC=$!
sleep 1

./modbus_server & SRV=$!
sleep 1

./tlsgw server & GS=$!
sleep 1

./tlsgw client & GC=$!
sleep 1

./modbus_client 1503
sleep 1

kill $GC $GS $SRV $TC 2>/dev/null || true
kill -INT "$TC" 2>/dev/null || true
wait "$TC" || true

printf '\n[*] payload check\n'

MARKER="cafebabe00c8deadbeef"

PLAIN=$(tshark -r plain.pcap -T fields -e tcp.payload | tr -d ':')
TLS=$(tshark -r tls.pcap -T fields -t tcp.payload | tr -d ':')


printf 'plain.pcap: '
printf '%s\n' "$PLAIN" | grep -iF "$MARKER" || echo "No match"

printf 'tls.pcap: '
printf '%s\n' "$TLS" | grep -iF "$MARKER" || echo "No Match"
