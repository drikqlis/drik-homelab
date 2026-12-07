#!/bin/bash
# Seal key, CA and node certificates. Usage: bootstrap.sh <dir> <host>=<ip>...
set -euo pipefail
umask 077
mkdir -p "$1" && cd "$1"
shift

[ -e seal.key ] || openssl rand -out seal.key 32
[ -e ca.key ] || openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 7300 \
    -subj "/CN=OpenBao CA" -addext "keyUsage=critical,keyCertSign,cRLSign" -keyout ca.key -out ca.crt

for node in "$@"; do
    host=${node%%=*} ip=${node#*=}
    [ -e "$host.crt" ] && continue
    openssl req -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -subj "/CN=$host" -keyout "$host.key" -out "$host.csr"
    openssl x509 -req -in "$host.csr" -CA ca.crt -CAkey ca.key -days 3650 -out "$host.crt" -extfile <(cat <<EXT
basicConstraints=critical,CA:FALSE
keyUsage=critical,digitalSignature
extendedKeyUsage=serverAuth,clientAuth
subjectAltName=DNS:$host,DNS:bao.drik.it,IP:$ip
EXT
)
    rm "$host.csr"
done
