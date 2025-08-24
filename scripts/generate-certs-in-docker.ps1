param(
  [string]$Password = "your-password"
)

# Скрипт запускает Linux-контейнер и внутри него генерирует сертификаты и хранилища
# без использования WSL. Требуется Docker Desktop.

$Image = "debian:bookworm-slim"
$WorkDir = "/work"

# Устанавливаем необходимые утилиты и запускаем bash-скрипт генерации
$cmd = "apt-get update && apt-get install -y openssl openjdk-17-jdk-headless && bash scripts/generate-certs.sh $Password"

docker run --rm -v ${PWD}:$WorkDir -w $WorkDir $Image bash -lc $cmd 