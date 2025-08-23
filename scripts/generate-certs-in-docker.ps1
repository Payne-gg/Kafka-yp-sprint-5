param(
  [string]$Password = "your-password"
)

$Image = "debian:bookworm-slim"
$WorkDir = "/work"

$cmd = "apt-get update && apt-get install -y openssl openjdk-17-jdk-headless && bash scripts/generate-certs.sh $Password"

docker run --rm -v ${PWD}:$WorkDir -w $WorkDir $Image bash -lc $cmd 