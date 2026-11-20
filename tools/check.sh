#!/bin/sh
# Compile each named source to IR and show only the errors: tools/check.sh src/a.adb ...
cd "$(dirname "$0")/.." || exit 1
for f in "$@"; do
  ~/dev/ada/TurboAda/bin-linux/ta -w -I src --ir "$f" -o /tmp/claude-1000/ta-check.ll 2>&1 | grep -A3 -E 'error' | grep -v '^--$' | head -${LINES_MAX:-40}
done
