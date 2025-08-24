import os
import sys
import time
from typing import Optional
from confluent_kafka import Consumer, KafkaException, KafkaError

# Простой SSL-консьюмер для Kafka с обработкой ошибок и диагностикой
# Обрабатываются случаи:
# - отсутствуют файлы сертификатов/ключей
# - брокер(а) недоступны / TLS-ошибки / таймауты подключения
# - ошибки авторизации (ACL) и другие ошибки брокера

CA_PATH = "certs/ca/ca.crt"
CERT_PATH = "certs/clients/consumer/consumer-client.crt"
KEY_PATH = "certs/clients/consumer/consumer-client.key"
BOOTSTRAP = os.getenv("KAFKA_BOOTSTRAP", "localhost:19193,localhost:29193,localhost:39193")  # можно переопределить переменной окружения


def validate_files() -> Optional[str]:
    missing = [p for p in (CA_PATH, CERT_PATH, KEY_PATH) if not os.path.exists(p)]
    if missing:
        return f"Отсутствуют файлы SSL: {missing}"
    return None


if __name__ == "__main__":
    error = validate_files()
    if error:
        print(error)
        sys.exit(2)

    consumer_conf = {
        "bootstrap.servers": BOOTSTRAP,
        "group.id": "consumer-ssl-group",
        "auto.offset.reset": "earliest",
        "security.protocol": "SSL",
        "ssl.ca.location": CA_PATH,
        "ssl.certificate.location": CERT_PATH,
        "ssl.key.location": KEY_PATH,
        "ssl.endpoint.identification.algorithm": "https",
        # Если ключ защищён паролем: "ssl.key.password": "your-password",
        # Сетевые таймауты, чтобы быстрее выявлять недоступность
        "socket.timeout.ms": 5000,
        "reconnect.backoff.ms": 250,
        "reconnect.backoff.max.ms": 2000,
        # Контроль сессии
        "session.timeout.ms": 10000,
        "enable.auto.commit": True,
    }

    try:
        consumer = Consumer(consumer_conf)
    except Exception as e:
        print(f"Не удалось создать консьюмера: {e}")
        sys.exit(3)

    topics = ["topic-1", "topic-2"]
    try:
        consumer.subscribe(topics)
    except KafkaException as e:
        print(f"Ошибка подписки на топики {topics}: {e}")
        consumer.close()
        sys.exit(4)

    start = time.time()
    runtime_seconds = int(os.getenv("CONSUMER_RUNTIME", "20"))

    print("Ожидание сообщений (завершится автоматически)...")
    try:
        while True:
            if time.time() - start > runtime_seconds:
                break
            try:
                message = consumer.poll(1.0)
            except KafkaException as e:
                print(f"Ошибка poll(): {e}")
                continue

            if message is None:
                continue
            if message.error():
                err = message.error()
                # Фатальные ошибки — выходим
                if isinstance(err, KafkaError) and err.fatal():
                    print(f"Фатальная ошибка: {err}")
                    break
                print(f"Ошибка сообщения: {err}")
                continue

            try:
                key = message.key().decode("utf-8") if message.key() else None
                value = message.value().decode("utf-8") if message.value() else None
                print(
                    f"Получено: topic={message.topic()}, partition={message.partition()}, offset={message.offset()}, key={key}, value={value}"
                )
            except Exception as e:
                print(f"Ошибка обработки сообщения: {e}")
                continue
    except KeyboardInterrupt:
        print("Остановлено пользователем")
    finally:
        try:
            consumer.close()
        except Exception:
            pass
        print("Консьюмер завершён.") 