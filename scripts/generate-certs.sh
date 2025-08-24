#!/usr/bin/env bash
set -euo pipefail

# Скрипт генерирует:
# - Корневой центр сертификации (CA)
# - Сертификаты и ключи для брокеров (kafka-1..3), keystore/truststore
# - Клиентские сертификаты (producer, consumer, admin)
# Требования: openssl, keytool

PASSWORD=${1:-your-password}
ROOT_DIR=$(pwd)
CERTS_DIR="$ROOT_DIR/certs"

# Создаём директории назначения
mkdir -p "$CERTS_DIR/ca" "$CERTS_DIR/kafka-1" "$CERTS_DIR/kafka-2" "$CERTS_DIR/kafka-3" "$CERTS_DIR/clients/producer" "$CERTS_DIR/clients/consumer" "$CERTS_DIR/clients/admin"

# 1) Создаём Root CA, если ещё не создан
if [ ! -f "$CERTS_DIR/ca/ca.crt" ]; then
  # Самоподписанный сертификат (-x509), RSA 4096, срок 10 лет
  openssl req -new -nodes -x509 -days 3650 \
    -newkey rsa:4096 \
    -keyout "$CERTS_DIR/ca/ca.key" \
    -out "$CERTS_DIR/ca/ca.crt" \
    -subj "/C=RU/O=Yandex/OU=Practice/L=Moscow/CN=yandex-practice-kafka-ca"
  # Объединяем в PEM-цепочку для -chain
  cat "$CERTS_DIR/ca/ca.crt" "$CERTS_DIR/ca/ca.key" > "$CERTS_DIR/ca/ca.pem"
fi

# Функция генерации для брокера
create_broker() {
  local broker=$1
  local host_dns=$2
  local external_port=$3
  local dir="$CERTS_DIR/$broker"
  local cnf="$dir/$broker.cnf"

  # Конфиг с SAN (DNS/IP), обязательным для TLS проверки имени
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

  # Генерация ключа и CSR для брокера
  openssl req -new -newkey rsa:2048 -nodes \
    -keyout "$dir/$broker.key" \
    -out "$dir/$broker.csr" \
    -config "$cnf"

  # Подписываем CSR нашим CA, добавляя расширения v3_req
  openssl x509 -req -days 3650 \
    -in "$dir/$broker.csr" \
    -CA "$CERTS_DIR/ca/ca.crt" \
    -CAkey "$CERTS_DIR/ca/ca.key" \
    -CAcreateserial \
    -out "$dir/$broker.crt" \
    -extfile "$cnf" -extensions v3_req

  # Создаём PKCS12 keystore с цепочкой
  openssl pkcs12 -export \
    -in "$dir/$broker.crt" \
    -inkey "$dir/$broker.key" \
    -chain -CAfile "$CERTS_DIR/ca/ca.pem" \
    -name "$broker" \
    -out "$dir/kafka.$broker.keystore.pkcs12" \
    -password pass:$PASSWORD

  # Создаём truststore (JKS) и импортируем CA
  keytool -import \
    -file "$CERTS_DIR/ca/ca.crt" \
    -alias ca \
    -keystore "$dir/kafka.$broker.truststore.jks" \
    -storepass $PASSWORD \
    -noprompt

  # Файлы с паролями для Kafka
  echo "$PASSWORD" > "$dir/${broker}_sslkey_creds"
  echo "$PASSWORD" > "$dir/${broker}_keystore_creds"
  echo "$PASSWORD" > "$dir/${broker}_truststore_creds"
}

# Функция генерации клиентского сертификата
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

# Генерация для трёх брокеров
create_broker "kafka-1" "kafka-1" 19093
create_broker "kafka-2" "kafka-2" 29093
create_broker "kafka-3" "kafka-3" 39093

# Клиентские сертификаты
create_client producer
create_client consumer
create_client admin

echo "Certificates generated under: $CERTS_DIR" 