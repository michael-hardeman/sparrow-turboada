#!/usr/bin/env bash
# Builds and runs every test program. Run from anywhere, after tests/servers.sh has started the servers.
set -uo pipefail
shopt -s nullglob
cd "$(dirname "$0")"

./make_cert.sh || exit 1

# Valkey (plain, TLS), PostgreSQL and S3: the suites need them up.
for port in 16379 16380 15432 19000; do
  if ! (exec 3<>"/dev/tcp/127.0.0.1/$port") 2>/dev/null; then
    echo "nothing listens on localhost:$port: start the test servers first with tests/servers.sh (podman or docker)" >&2
    exit 1
  fi
done
ta -P tests.gpr || exit 1

status=0
for test in bin/*_tests bin/*_tests.exe; do
  "$test" || status=1
done
exit $status
