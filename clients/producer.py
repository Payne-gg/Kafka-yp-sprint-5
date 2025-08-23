import uuid
from confluent_kafka import Producer

if __name__ == "__main__":
    producer_conf = {
        "bootstrap.servers": "localhost:19093",
        "security.protocol": "SSL",
        "ssl.ca.location": "certs/ca/ca.crt",
        "ssl.certificate.location": "certs/clients/producer/producer-client.crt",
        "ssl.key.location": "certs/clients/producer/producer-client.key",
        "ssl.endpoint.identification.algorithm": "https",
        # If you protected keys with a password, also set: "ssl.key.password": "your-password",
    }
    producer = Producer(producer_conf)

    for topic in ("topic-1", "topic-2"):
        key = f"key-{uuid.uuid4()}"
        value = f"SSL message to {topic}"
        producer.produce(topic, key=key, value=value)
        print(f"Отправлено сообщение в {topic}: key={key}")

    producer.flush()
    print("Готово.") 