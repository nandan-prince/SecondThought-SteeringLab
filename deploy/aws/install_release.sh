#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 4 ]]; then
  echo "usage: install_release.sh S3_URI REGION PUBLIC_HOST RELEASE_ID" >&2
  exit 2
fi

source_uri=$1
aws_region=$2
public_host=$3
release_id=$4
release_root=/opt/steering-llms/releases
release_dir=$release_root/$release_id
archive=/tmp/steering-llms-source.tar.gz

mkdir -p "$release_dir"
aws s3 cp "$source_uri" "$archive" --region "$aws_region"
tar -xzf "$archive" -C "$release_dir" --strip-components=1
cd "$release_dir"

docker build --pull -t steering-llms:cpu -f deploy/Dockerfile .
docker volume create steering-llms-model-cache >/dev/null
docker volume create steering-llms-caddy-data >/dev/null
docker volume create steering-llms-caddy-config >/dev/null
docker network inspect steering-llms >/dev/null 2>&1 || docker network create steering-llms >/dev/null

docker run --rm \
  -e STEERING_LLMS_LAB_ONLY=true \
  -e SECONDTHOUGHT_WEBSITE_DEVICE=cpu \
  -e SECONDTHOUGHT_WEBSITE_PRECISION=float32 \
  -e HF_HOME=/cache/huggingface \
  -v steering-llms-model-cache:/cache/huggingface \
  steering-llms:cpu python deploy/cache_model.py

docker rm -f steering-llms-app steering-llms-caddy >/dev/null 2>&1 || true
docker run -d \
  --name steering-llms-app \
  --restart unless-stopped \
  --network steering-llms \
  --init \
  --shm-size 1g \
  --security-opt no-new-privileges:true \
  --log-opt max-size=10m \
  --log-opt max-file=3 \
  -e STEERING_LLMS_LAB_ONLY=true \
  -e SECONDTHOUGHT_WEBSITE_DEVICE=cpu \
  -e SECONDTHOUGHT_WEBSITE_PRECISION=float32 \
  -e HF_HOME=/cache/huggingface \
  -e OMP_NUM_THREADS=2 \
  -e MKL_NUM_THREADS=2 \
  -v steering-llms-model-cache:/cache/huggingface \
  steering-llms:cpu

for attempt in $(seq 1 90); do
  if docker exec steering-llms-app python -c \
    "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8001/health/ready', timeout=4)"; then
    break
  fi
  if [[ $attempt -eq 90 ]]; then
    docker logs --tail 200 steering-llms-app
    exit 1
  fi
  sleep 10
done

docker run -d \
  --name steering-llms-caddy \
  --restart unless-stopped \
  --network steering-llms \
  -p 80:80 \
  -p 443:443 \
  -e PUBLIC_HOST="$public_host" \
  -v "$release_dir/deploy/Caddyfile:/etc/caddy/Caddyfile:ro" \
  -v steering-llms-caddy-data:/data \
  -v steering-llms-caddy-config:/config \
  caddy:2.10-alpine

echo "Steering LLMs release $release_id is running at https://$public_host"
