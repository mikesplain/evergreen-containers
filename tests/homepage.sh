#!/usr/bin/env bash
set -euo pipefail
: "${IMAGE:?IMAGE must identify the locally built image}"
: "${TIMEOUT_SECONDS:=300}"
script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
expected_next=$(node -p 'require(process.argv[1]).dependencies.next' "$script_dir/../overlays/homepage/package.json")
name="evergreen-homepage-${RANDOM}"
cleanup() {
  result=$?
  if (( result != 0 )); then docker logs "$name" || true; fi
  docker rm -f "$name" >/dev/null 2>&1 || true
}
trap cleanup EXIT
docker run --detach --name "$name" --network host --tmpfs /app/config \
  --security-opt no-new-privileges -e HOMEPAGE_ALLOWED_HOSTS=127.0.0.1:3000 "$IMAGE" >/dev/null
deadline=$((SECONDS + TIMEOUT_SECONDS))
until curl --fail --silent http://127.0.0.1:3000/api/healthcheck >/dev/null; do
  if (( SECONDS >= deadline )) || [[ "$(docker inspect --format '{{.State.Running}}' "$name")" != true ]]; then
    docker logs "$name"; exit 1
  fi
  sleep 2
done
curl --fail --silent http://127.0.0.1:3000/ >/dev/null
docker exec "$name" node -e 'const actual = require("next/package.json").version; if (actual !== process.argv[1]) { console.error(`Expected Next.js ${process.argv[1]}, got ${actual}`); process.exit(1); }' "$expected_next"
echo 'Homepage health, page and patched Next.js contract passed'
