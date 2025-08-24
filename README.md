## Кластер Kafka (3 брокера) с SSL и ACL (Zookeeper)

### Предпосылки
- Docker и Docker Compose
- Python 3.12 (Windows): рекомендуется `Python 3.12.x` + venv

### Зависимости для Python-клиентов (проверенная связка)
- Windows 10/11 x64
- Python 3.12.x (установить через `winget install -e --id Python.Python.3.12`)
- Виртуальное окружение: `py -3.12 -m venv .venv`
- Пакеты: `confluent-kafka==2.5.0`
  - Установка: `.venv\Scripts\python -m pip install confluent-kafka==2.5.0`

Примечание: при других версиях Python может потребоваться компилятор для сборки пакета. Для 3.12 имеются готовые колёса под Windows.

Если генерируете сертификаты локально (без Docker):
- OpenSSL (например, `winget install -e --id ShiningLight.OpenSSL.Light`)
- JDK 17+ (для `keytool`), например, `winget install -e --id EclipseAdoptium.Temurin.17.JDK`

### 1) Генерация сертификатов (внутри Linux-контейнера)

В PowerShell (Windows):

```powershell
# Параметр - пароль для keystore/truststore и PKCS12
powershell -ExecutionPolicy Bypass -File scripts/generate-certs-in-docker.ps1 -Password "your-password"
```

Сертификаты появятся в `certs/`:
- `certs/ca` — корневой CA
- `certs/kafka-1`, `certs/kafka-2`, `certs/kafka-3` — для брокеров
- `certs/clients/*` — для клиентов (producer, consumer, admin)

### 2) Запуск кластера

```powershell
docker compose up -d --build
```
Порты SSL для клиентов: `19093`, `29093`, `39093`.

### 3) Создание топиков и ACL

```powershell
bash scripts/setup-topics-and-acls.sh
```
(Можно из PowerShell: `wsl bash scripts/setup-topics-and-acls.sh` или через Git Bash)

Создаётся `topic-1` и `topic-2`. ACL:
- producer: Write/Create/Describe на оба топика
- consumer: Read/Describe только на `topic-1` (+ доступ к группе `consumer-ssl-group`)
- явный deny Read на `topic-2` для consumer

### 4) Тест продюсера и консьюмера

Создайте и активируйте виртуальное окружение, установите зависимости:
```powershell
py -3.12 -m venv .venv
.venv\Scripts\python -m pip install -U pip
.venv\Scripts\python -m pip install confluent-kafka==2.5.0
```

Отправка сообщений:
```powershell
.venv\Scripts\python clients/producer.py
```

Чтение сообщений:
```powershell
.venv\Scripts\python clients/consumer.py
```
Ожидаем, что чтение с `topic-1` разрешено, а по `topic-2` возможны ошибки ACL.

### Примечания
- Авторизация по SSL использует CN сертификата клиента как principal: `producer-client`, `consumer-client`, `admin-client`.
- Переменная `KAFKA_SUPER_USERS` включает всех брокеров и `admin`, чтобы админ мог управлять ACL.
- Используется Zookeeper, а не KRaft, как и требовалось. 