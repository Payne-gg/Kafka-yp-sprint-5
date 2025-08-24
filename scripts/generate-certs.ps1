param(
  [string]$Password = "your-password"
)

# Локальная генерация сертификатов/хранилищ на Windows без Docker/WSL.
# Требуются утилиты:
#  - openssl (например, Win64 OpenSSL Light)
#  - keytool (в составе JDK 17+)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$Root = (Resolve-Path .).Path
$Certs = Join-Path $Root 'certs'

# Подготовка каталогов
$null = New-Item -ItemType Directory -Force -Path (Join-Path $Certs 'ca')
$null = New-Item -ItemType Directory -Force -Path (Join-Path $Certs 'kafka-1')
$null = New-Item -ItemType Directory -Force -Path (Join-Path $Certs 'kafka-2')
$null = New-Item -ItemType Directory -Force -Path (Join-Path $Certs 'kafka-3')
$null = New-Item -ItemType Directory -Force -Path (Join-Path $Certs 'clients/producer')
$null = New-Item -ItemType Directory -Force -Path (Join-Path $Certs 'clients/consumer')
$null = New-Item -ItemType Directory -Force -Path (Join-Path $Certs 'clients/admin')

function Exec($cmd) {
  Write-Host "> $cmd" -ForegroundColor Cyan
  & powershell -NoProfile -Command $cmd
}

# Проверяем наличие openssl / keytool
if (-not (Get-Command openssl -ErrorAction SilentlyContinue)) {
  throw "openssl не найден. Установите Win64 OpenSSL (например, choco install openssl-light) и перезапустите терминал."
}
if (-not (Get-Command keytool -ErrorAction SilentlyContinue)) {
  throw "keytool не найден. Установите JDK 17+ (например, choco install openjdk17) и перезапустите терминал."
}

# 1) Root CA (если нет)
if (-not (Test-Path (Join-Path $Certs 'ca/ca.crt'))) {
  Exec "openssl req -new -nodes -x509 -days 3650 -newkey rsa:4096 -keyout `"$Certs/ca/ca.key`" -out `"$Certs/ca/ca.crt`" -subj '/C=RU/O=Yandex/OU=Practice/L=Moscow/CN=yandex-practice-kafka-ca'"
  Exec "powershell -NoProfile -Command \"Get-Content `'$Certs/ca/ca.crt`' , `'$Certs/ca/ca.key`' | Set-Content `'$Certs/ca/ca.pem`'\""
}

function New-BrokerCert($name) {
  $dir = Join-Path $Certs $name
  $cnf = Join-Path $dir "$name.cnf"
  @"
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
CN = $name

[v3_req]
subjectKeyIdentifier = hash
basicConstraints = CA:FALSE
nsComment = "OpenSSL Generated Certificate"
keyUsage = critical, digitalSignature, keyEncipherment
extendedKeyUsage = serverAuth, clientAuth
subjectAltName = @alt_names

[alt_names]
DNS.1 = $name
DNS.2 = localhost
IP.1 = 127.0.0.1
"@ | Set-Content -NoNewline $cnf

  # Ключ/CSR брокера
  Exec "openssl req -new -newkey rsa:2048 -nodes -keyout `"$dir/$name.key`" -out `"$dir/$name.csr`" -config `"$cnf`""
  # Подпись CSR CA
  Exec "openssl x509 -req -days 3650 -in `"$dir/$name.csr`" -CA `"$Certs/ca/ca.crt`" -CAkey `"$Certs/ca/ca.key`" -CAcreateserial -out `"$dir/$name.crt`" -extfile `"$cnf`" -extensions v3_req"
  # Keystore PKCS12
  Exec "openssl pkcs12 -export -in `"$dir/$name.crt`" -inkey `"$dir/$name.key`" -chain -CAfile `"$Certs/ca/ca.pem`" -name `"$name`" -out `"$dir/kafka.$name.keystore.pkcs12`" -password pass:$Password"
  # Truststore JKS
  Exec "keytool -import -file `"$Certs/ca/ca.crt`" -alias ca -keystore `"$dir/kafka.$name.truststore.jks`" -storepass $Password -noprompt"
  # Пароли для Kafka
  Set-Content -Path (Join-Path $dir "${name}_sslkey_creds") -Value $Password
  Set-Content -Path (Join-Path $dir "${name}_keystore_creds") -Value $Password
  Set-Content -Path (Join-Path $dir "${name}_truststore_creds") -Value $Password
}

function New-ClientCert($name) {
  $dir = Join-Path $Certs "clients/$name"
  $cnf = Join-Path $dir "$name.cnf"
  @"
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
"@ | Set-Content -NoNewline $cnf

  # Ключ/CSR клиента
  Exec "openssl req -new -newkey rsa:2048 -nodes -keyout `"$dir/$name-client.key`" -out `"$dir/$name-client.csr`" -config `"$cnf`""
  # Подпись CSR CA
  Exec "openssl x509 -req -days 3650 -in `"$dir/$name-client.csr`" -CA `"$Certs/ca/ca.crt`" -CAkey `"$Certs/ca/ca.key`" -CAcreateserial -out `"$dir/$name-client.crt`""
}

# Брокеры
New-BrokerCert 'kafka-1'
New-BrokerCert 'kafka-2'
New-BrokerCert 'kafka-3'

# Клиенты
New-ClientCert 'producer'
New-ClientCert 'consumer'
New-ClientCert 'admin'

Write-Host "Certificates generated under: $Certs" -ForegroundColor Green 