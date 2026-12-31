#!/usr/bin/env bash

set -euo pipefail

: "${IMAGE:?IMAGE must identify the locally built image}"
: "${TIMEOUT_SECONDS:=240}"

# Check every vendored copy and the bundled driver on each native CI platform.
docker run --rm --interactive --entrypoint python "$IMAGE" \
  < "$(dirname "$0")/flaresolverr-packaging.py"

container_name="evergreen-flaresolverr-${RANDOM}"

cleanup() {
  result=$?
  if (( result != 0 )); then docker logs "$container_name" || true; fi
  docker rm -f "$container_name" >/dev/null 2>&1 || true
}
trap cleanup EXIT

docker run \
  --detach \
  --name "$container_name" \
  --network host \
  --security-opt no-new-privileges \
  "$IMAGE" >/dev/null

deadline=$((SECONDS + TIMEOUT_SECONDS))
until curl --fail --silent --show-error http://127.0.0.1:8191/health >/dev/null 2>&1; do
  if ! docker inspect --format '{{.State.Running}}' "$container_name" | grep -qx true; then
    docker logs "$container_name"
    echo "Flaresolverr exited before becoming healthy."
    exit 1
  fi
  if (( SECONDS >= deadline )); then
    docker logs "$container_name"
    echo "Timed out waiting for Flaresolverr health endpoint."
    exit 1
  fi
  sleep 2
done

response=$(
  curl \
    --fail-with-body \
    --silent \
    --show-error \
    --max-time "$TIMEOUT_SECONDS" \
    --header "Content-Type: application/json" \
    --data '{"cmd":"request.get","url":"https://example.com/","maxTimeout":120000}' \
    http://127.0.0.1:8191/v1
) || { printf '%s\n' "$response" >&2; exit 1; }

# Check target content as well: upstream synthesizes solution.status=200.
RESPONSE="$response" node "$(dirname "$0")/flaresolverr-response.mjs"
