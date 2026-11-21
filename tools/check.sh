#!/bin/sh
# Compile each named source to IR and show the errors in that unit only: tools/check.sh src/a.adb ...
# ALL=1 shows the errors of the units it depends on too. An example's own folder and examples/common are
# searched as well.
cd "$(dirname "$0")/.." || exit 1
for f in "$@"; do
  stem=$(basename "$f" | sed 's/\.ad[sb]$//')
  dir=$(dirname "$f")
  out=$(~/dev/ada/TurboAda/bin-linux/ta -w -I src -I examples/common/src -I "$dir" --ir "$f" \
        -o /tmp/claude-1000/ta-check.ll 2>&1)
  if [ -n "$ALL" ]; then printf '%s\n' "$out" | grep -A3 -E 'error' | grep -v '^--$' | head -${LINES_MAX:-40}
  else printf '%s\n' "$out" | grep -A2 -E "^([^ :]*/)?$stem\.ad[sb]:[0-9]+:[0-9]+: error" | grep -v '^--$' \
         | head -${LINES_MAX:-40}
  fi
done
