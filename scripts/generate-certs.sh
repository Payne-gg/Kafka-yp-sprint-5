#!/usr/bin/env bash
set -euo pipefail

PASSWORD=${1:-your-password}
ROOT_DIR=$(pwd)
CERTS_DIR="$ROOT_DIR/certs"

mkdir -p "$CERTS_DIR/ca" "$CERTS_DIR/kafka-1" "$CERTS_DIR/kafka-2" "$CERTS_DIR/kafka-3" "$CERTS_DIR/clients/producer" "$CERTS_DIR/clients/consumer" "$CERTS_DIR/clients/admin"

# 1) Create Root CA
if [ ! -f "$CERTS_DIR/ca/ca.crt" ]; then
  openssl req -new -nodes -x509 -days 3650 \
    -newkey rsa:4096 \
    -keyout "$CERTS_DIR/ca/ca.key" \
    -out "$CERTS_DIR/ca/ca.crt" \
    -subj "/C=RU/O=Yandex/OU=Practice/L=Moscow/CN=yandex-practice-kafka-ca"
  cat "$CERTS_DIR/ca/ca.crt" "$CERTS_DIR/ca/ca.key" > "$CERTS_DIR/ca/ca.pem"
fi

create_broker() {
  local broker=$1
  local host_dns=$2
  local external_port=$3
  local dir="$CERTS_DIR/$broker"
  local cnf="$dir/$broker.cnf"

  cat > "$cnf" <<EOF
[req]
prompt = no
distinguished_name = dn
default_md = sha256
default_bits = 4096
req_extensions = v3_req

[dn]
C = RU
O = Yandex
OU = Practice
L = Moscow
CN = $broker

[v3_req]
subjectKeyIdentifier = hash
basicConstraints = CA:FALSE
nsComment = "OpenSSL Generated Certificate"
keyUsage = critical, digitalSignature, keyEncipherment
extendedKeyUsage = serverAuth, clientAuth
subjectAltName = @alt_names

[alt_names]
DNS.1 = $host_dns
DNS.2 = $broker
DNS.3 = localhost
IP.1 = 127.0.0.1
EOF

  openssl req -new -newkey rsa:2048 -nodes \
    -keyout "$dir/$broker.key" \
    -out "$dir/$broker.csr" \
    -config "$cnf"

  openssl x509 -req -days 3650 \
    -in "$dir/$broker.csr" \
    -CA "$CERTS_DIR/ca/ca.crt" \
    -CAkey "$CERTS_DIR/ca/ca.key" \
    -CAcreateserial \
    -out "$dir/$broker.crt" \
    -extfile "$cnf" -extensions v3_req

  openssl pkcs12 -export \
    -in "$dir/$broker.crt" \
    -inkey "$dir/$broker.key" \
    -chain -CAfile "$CERTS_DIR/ca/ca.pem" \
    -name "$broker" \
    -out "$dir/kafka.$broker.keystore.pkcs12" \
    -password pass:$PASSWORD

  keytool -import \
    -file "$CERTS_DIR/ca/ca.crt" \
    -alias ca \
    -keystore "$dir/kafka.$broker.truststore.jks" \
    -storepass $PASSWORD \
    -noprompt

  echo "$PASSWORD" > "$dir/${broker}_sslkey_creds"
  echo "$PASSWORD" > "$dir/${broker}_keystore_creds"
  echo "$PASSWORD" > "$dir/${broker}_truststore_creds"
}

create_client() {
  local name=$1
  local dir="$CERTS_DIR/clients/$name"
  local cnf="$dir/$name.cnf"
  mkdir -p "$dir"

  cat > "$cnf" <<EOF
[req]
prompt = no
distinguished_name = dn
default_md = sha256
default_bits = 2048

[dn]
C = RU
O = Yandex
OU = Practice
L = Moscow
CN = ${name}-client
EOF

  openssl req -new -newkey rsa:2048 -nodes \
    -keyout "$dir/$name-client.key" \
    -out "$dir/$name-client.csr" \
    -config "$cnf"

  openssl x509 -req -days 3650 \
    -in "$dir/$name-client.csr" \
    -CA "$CERTS_DIR/ca/ca.crt" \
    -CAkey "$CERTS_DIR/ca/ca.key" \
    -CAcreateserial \
    -out "$dir/$name-client.crt"
}

create_broker "kafka-1" "kafka-1" 19093
create_broker "kafka-2" "kafka-2" 29093
create_broker "kafka-3" "kafka-3" 39093

create_client producer
create_client consumer
create_client admin

echo "Certificates generated under: $CERTS_DIR" 