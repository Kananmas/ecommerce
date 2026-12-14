#!/usr/bin/env bash

set -Eeuo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
API_DIR="$ROOT_DIR/figure-api"
FRONTEND_DIR="$ROOT_DIR/figure-commerece"
IMAGES_DIR="$ROOT_DIR/product-images"
IMAGES_PORT="${IMAGES_PORT:-8080}"

usage() {
  cat <<'EOF'
Usage: ./run.sh [development|production]

Starts the Figure API, commerce frontend, and product image server.

Environment variables:
  IMAGES_PORT  Port used by http-server (default: 8080)
EOF
}

MODE="${1:-development}"
case "$MODE" in
  dev | development)
    MODE="development"
    API_SCRIPT="dev"
    FRONTEND_SCRIPT="dev"
    IMAGE_CACHE_SECONDS="-1"
    ;;
  prod | production)
    MODE="production"
    API_SCRIPT="start"
    FRONTEND_SCRIPT="start"
    IMAGE_CACHE_SECONDS="3600"
    ;;
  -h | --help)
    usage
    exit 0
    ;;
  *)
    printf 'Error: unsupported mode: %s\n\n' "$MODE" >&2
    usage >&2
    exit 2
    ;;
esac

for directory in "$API_DIR" "$FRONTEND_DIR" "$IMAGES_DIR"; do
  if [[ ! -d "$directory" ]]; then
    printf 'Error: required directory does not exist: %s\n' "$directory" >&2
    exit 1
  fi
done

for command in npm http-server; do
  if ! command -v "$command" >/dev/null 2>&1; then
    printf 'Error: required command is not installed: %s\n' "$command" >&2
    exit 1
  fi
done

if [[ ! -d "$API_DIR/node_modules" || ! -d "$FRONTEND_DIR/node_modules" ]]; then
  printf 'Error: dependencies are missing. Run npm install in figure-api and figure-commerece.\n' >&2
  exit 1
fi

if [[ "$MODE" == "production" ]]; then
  printf 'Building commerce frontend for production...\n'
  npm --prefix "$FRONTEND_DIR" run build
fi

PIDS=()
shutting_down=false

stop_services() {
  if [[ "$shutting_down" == true ]]; then
    return
  fi

  shutting_down=true
  trap - INT TERM EXIT

  if (( ${#PIDS[@]} > 0 )); then
    printf '\nStopping all services...\n'
    kill "${PIDS[@]}" 2>/dev/null || true
    wait "${PIDS[@]}" 2>/dev/null || true
  fi
}

trap stop_services INT TERM EXIT

printf 'Starting services in %s mode...\n' "$MODE"
printf '  Frontend:      http://localhost:3000\n'
printf '  API:           http://localhost:4050\n'
printf '  Product images: http://localhost:%s\n' "$IMAGES_PORT"

(
  cd "$API_DIR"
  NODE_ENV="$MODE" ENVIROMENT="$MODE" npm run "$API_SCRIPT"
) &
PIDS+=("$!")

(
  cd "$FRONTEND_DIR"
  NODE_ENV="$MODE" npm run "$FRONTEND_SCRIPT"
) &
PIDS+=("$!")

http-server "$IMAGES_DIR" -p "$IMAGES_PORT" "-c$IMAGE_CACHE_SECONDS" &
PIDS+=("$!")

set +e
wait -n "${PIDS[@]}"
status=$?
set -e

if [[ "$shutting_down" == false ]]; then
  printf '\nA service exited (status %d); stopping the remaining services.\n' "$status" >&2
fi

exit "$status"
