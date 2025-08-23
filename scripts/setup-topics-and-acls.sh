#!/usr/bin/env bash
set -euo pipefail

TOPIC1=${TOPIC1:-topic-1}
TOPIC2=${TOPIC2:-topic-2}
BOOTSTRAP=${BOOTSTRAP:-kafka-1:9093}
ADMIN_CONFIG=${ADMIN_CONFIG:-/etc/kafka/secrets/admin-client.properties}

# Create topics via bootstrap-server (SSL)
docker exec kafka-1 kafka-topics --create --if-not-exists --bootstrap-server $BOOTSTRAP --command-config $ADMIN_CONFIG --topic $TOPIC1 --replication-factor 3 --partitions 3

docker exec kafka-1 kafka-topics --create --if-not-exists --bootstrap-server $BOOTSTRAP --command-config $ADMIN_CONFIG --topic $TOPIC2 --replication-factor 3 --partitions 3

# ACLs using bootstrap-server (SSL)
# Allow producer on both topics
for T in $TOPIC1 $TOPIC2; do
  docker exec kafka-1 kafka-acls --bootstrap-server $BOOTSTRAP --command-config $ADMIN_CONFIG \
    --add --allow-principal User:producer-client --topic $T \
    --operation Write --operation Create --operation Describe
done

# Allow consumer on topic-1 only (topic + group)
docker exec kafka-1 kafka-acls --bootstrap-server $BOOTSTRAP --command-config $ADMIN_CONFIG \
  --add --allow-principal User:consumer-client --topic $TOPIC1 \
  --operation Read --operation Describe

docker exec kafka-1 kafka-acls --bootstrap-server $BOOTSTRAP --command-config $ADMIN_CONFIG \
  --add --allow-principal User:consumer-client --group consumer-ssl-group \
  --operation Read --operation Describe

# Explicitly deny consumer read on topic-2
docker exec kafka-1 kafka-acls --bootstrap-server $BOOTSTRAP --command-config $ADMIN_CONFIG \
  --add --deny-principal User:consumer-client --topic $TOPIC2 --operation Read

echo "Topics and ACLs configured." 