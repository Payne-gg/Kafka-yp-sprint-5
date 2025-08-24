import os
import sys
import uuid
import time
from typing import Optional
from confluent_kafka import Producer, KafkaError

# Простой SSL-продюсер для Kafka с обработкой ошибок и диагностикой
# Обрабатываются случаи:
# - отсутствуют файлы сертификатов/ключей
# - брокер(а) недоступны / TLS-ошибки / таймауты подключения
# - ошибки доставки сообщений (ACL, авторизация, сетевые)

CA_PATH = "certs/ca/ca.crt"
CERT_PATH = "certs/clients/producer/producer-client.crt"
KEY_PATH = "certs/clients/producer/producer-client.key"
BOOTSTRAP = os.getenv("KAFKA_BOOTSTRAP", "localhost:19193,localhost:29193,localhost:39193")  # можно переопределить переменной окружения


def validate_files() -> Optional[str]:
    missing = [p for p in (CA_PATH, CERT_PATH, KEY_PATH) if not os.path.exists(p)]
    if missing:
        return f"Отсутствуют файлы SSL: {missing}"
    return None


def on_delivery(err, msg):
    if err is not None:
        print(f"Ошибка доставки: topic={msg.topic()}, key={msg.key()}, err={err}")
    else:
        print(f"Доставлено: topic={msg.topic()}, partition={msg.partition()}, offset={msg.offset()}")


if __name__ == "__main__":
    error = validate_files()
    if error:
        print(error)
        sys.exit(2)

    producer_conf = {
        "bootstrap.servers": BOOTSTRAP,
        "security.protocol": "SSL",
        "ssl.ca.location": CA_PATH,
        "ssl.certificate.location": CERT_PATH,
        "ssl.key.location": KEY_PATH,
        "ssl.endpoint.identification.algorithm": "https",
        # Если ключ защищён паролем: "ssl.key.password": "your-password",
        # Уменьшаем таймауты подключения, чтобы быстрее выявлять недоступность
        "socket.timeout.ms": 5000,
        "reconnect.backoff.ms": 250,
        "reconnect.backoff.max.ms": 2000,
        # Требуем подтверждения от лидера
        "acks": "1",
        # Ограничим размер очереди на случай недоступности брокера
        "queue.buffering.max.messages": 10000,
    }

    try:
        producer = Producer(producer_conf)
    except Exception as e:
        print(f"Не удалось создать продюсер: {e}")
        sys.exit(3)

    topics = ("topic-1", "topic-2")
    try:
        for topic in topics:
            key = f"key-{uuid.uuid4()}".encode("utf-8")
            value = f"SSL message to {topic} at {int(time.time())}".encode("utf-8")
            # При переполнении очереди пробуем подождать и повторить
            attempts_left = 3
            while attempts_left > 0:
                try:
                    producer.produce(topic, key=key, value=value, on_delivery=on_delivery)
                    break
                except BufferError:
                    # Очередь заполнена — отдаём управление для обработки колбэков и ждём
                    producer.poll(0.2)
                    attempts_left -= 1
                except Exception as e:
                    print(f"Ошибка produce в {topic}: {e}")
                    break
            # Обработать доставку в фоне
            producer.poll(0)
            print(f"Отправлено (в очередь) в {topic}: key={key.decode()}\n")

        # Ждём доставки, но не бесконечно
        remaining = producer.flush(timeout=10.0)
        if remaining > 0:
            print(f"Предупреждение: {remaining} сообщение(й) не удалось отправить за отведённое время")
    except KeyboardInterrupt:
        print("Остановлено пользователем")
    except Exception as e:
        print(f"Необработанная ошибка продюсера: {e}")
    finally:
        try:
            producer.flush(2.0)
        except Exception:
            pass
        print("Готово.") 