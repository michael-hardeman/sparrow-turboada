#!/usr/bin/env bash
# Starts every server the tests need (podman or docker): Valkey, PostgreSQL and an S3 store.
# Stop them with: podman rm -f sparrow-valkey-test sparrow-postgres-test sparrow-s3-test
set -euo pipefail
cd "$(dirname "$0")"
if ! command -v podman >/dev/null && ! command -v docker >/dev/null; then
  echo "the test servers need podman or docker" >&2
  exit 1
fi
./valkey_server.sh
./postgres_server.sh
./s3_server.sh
echo "test servers up: valkey on 16379 and 16380 (TLS), postgres on 15432, s3 on 19000"
