from confluent_kafka import Consumer
import time

if __name__ == "__main__":
    consumer_conf = {
        "bootstrap.servers": "localhost:19093",
        "group.id": "consumer-ssl-group",
        "auto.offset.reset": "earliest",
        "security.protocol": "SSL",
        "ssl.ca.location": "certs/ca/ca.crt",
        "ssl.certificate.location": "certs/clients/consumer/consumer-client.crt",
        "ssl.key.location": "certs/clients/consumer/consumer-client.key",
        "ssl.endpoint.identification.algorithm": "https",
        # If you protected keys with a password, also set: "ssl.key.password": "your-password",
    }

    consumer = Consumer(consumer_conf)
    consumer.subscribe(["topic-1", "topic-2"])
    start = time.time()
    try:
        print("Ожидание сообщений (скоро завершится автоматически)...")
        while True:
            if time.time() - start > 15:
                break
            message = consumer.poll(1.0)
            if message is None:
                continue
            if message.error():
                print(f"Ошибка: {message.error()}")
                continue
            key = message.key().decode("utf-8") if message.key() else None
            value = message.value().decode("utf-8") if message.value() else None
            print(f"Получено сообщение: topic={message.topic()}, key={key}, value={value}, offset={message.offset()}")
    finally:
        consumer.close() 