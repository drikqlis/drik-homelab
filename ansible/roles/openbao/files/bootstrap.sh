#!/bin/bash
# Seal key, CA and node certificates (post-quantum, ML-DSA). Usage: bootstrap.sh <dir> <host>=<ip>...
set -euo pipefail
umask 077
mkdir -p "$1" && cd "$1"
shift

# Go only reads ML-DSA keys stored as the seed
genkey() { openssl genpkey -algorithm ML-DSA-65 -provparam ml-dsa.output_formats=seed-only -out "$1"; }

compgen -G 'seal-*.key' >/dev/null || openssl rand -out seal-1.key 32
if [ ! -e ca.key ]; then
    genkey ca.key
    openssl req -x509 -key ca.key -days 7300 -subj "/CN=OpenBao CA" -addext "keyUsage=critical,keyCertSign,cRLSign" -out ca.crt
fi

for node in "$@"; do
    host=${node%%=*} ip=${node#*=}
    [ -e "$host.crt" ] && continue
    genkey "$host.key"
    openssl req -new -key "$host.key" -subj "/CN=$host" -out "$host.csr"
    openssl x509 -req -in "$host.csr" -CA ca.crt -CAkey ca.key -days 3650 -out "$host.crt" -extfile <(cat <<EXT
basicConstraints=critical,CA:FALSE
keyUsage=critical,digitalSignature
extendedKeyUsage=serverAuth,clientAuth
authorityKeyIdentifier=keyid
subjectAltName=DNS:$host,DNS:bao.drik.it,IP:$ip
EXT
)
    rm "$host.csr"
done
