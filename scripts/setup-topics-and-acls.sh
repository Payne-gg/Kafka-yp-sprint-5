#!/usr/bin/env bash
set -euo pipefail

# Скрипт создаёт два топика и настраивает ACL согласно заданию:
# - topic-1: доступен для продюсеров и консьюмеров
# - topic-2: продюсеры могут писать; консьюмерам запрещено читать
# Выполняется через SSL к брокеру (bootstrap-server), используя admin-client.properties

TOPIC1=${TOPIC1:-topic-1}
TOPIC2=${TOPIC2:-topic-2}
BOOTSTRAP=${BOOTSTRAP:-kafka-1:9093}
ADMIN_CONFIG=${ADMIN_CONFIG:-/etc/kafka/secrets/admin-client.properties}

# Создаём топики (репликация и партиции можно варьировать по окружению)
docker exec kafka-1 kafka-topics --create --if-not-exists --bootstrap-server $BOOTSTRAP --command-config $ADMIN_CONFIG --topic $TOPIC1 --replication-factor 1 --partitions 3

docker exec kafka-1 kafka-topics --create --if-not-exists --bootstrap-server $BOOTSTRAP --command-config $ADMIN_CONFIG --topic $TOPIC2 --replication-factor 1 --partitions 3

# ACL для продюсера на оба топика: Write/Create/Describe
for T in $TOPIC1 $TOPIC2; do
  docker exec kafka-1 kafka-acls --bootstrap-server $BOOTSTRAP --command-config $ADMIN_CONFIG \
    --add --allow-principal User:producer-client --topic $T \
    --operation Write --operation Create --operation Describe
done

# ACL для консьюмера: чтение только topic-1 и доступ к группе
docker exec kafka-1 kafka-acls --bootstrap-server $BOOTSTRAP --command-config $ADMIN_CONFIG \
  --add --allow-principal User:consumer-client --topic $TOPIC1 \
  --operation Read --operation Describe

docker exec kafka-1 kafka-acls --bootstrap-server $BOOTSTRAP --command-config $ADMIN_CONFIG \
  --add --allow-principal User:consumer-client --group consumer-ssl-group \
  --operation Read --operation Describe

# Явный запрет чтения topic-2 для консьюмера
docker exec kafka-1 kafka-acls --bootstrap-server $BOOTSTRAP --command-config $ADMIN_CONFIG \
  --add --deny-principal User:consumer-client --topic $TOPIC2 --operation Read

echo "Topics and ACLs configured." 