#!/bin/sh
# Builds every example (or those named) into bin/, each from source in one compile. `ta -P sparrow.gpr`
# compiles every unit, but its link of a main loses Sparrow.IO's body (undefined sparrow__io__close and
# friends), so the mains are built here instead.
#
#   tools/build.sh                 every example
#   tools/build.sh forum hello     those two
set -e
cd "$(dirname "$0")/.."
mkdir -p bin
TA=${TA:-$HOME/dev/ada/TurboAda/bin-linux/ta}
MAINS="hello:hello rest_service:rest_service static_site:static_site todo_app:todo_app blob_game:blob_game
forum:forum file_drop:file_drop notes_api:notes_api notes_api:token_issuer"
for Each in $MAINS; do
  App=${Each%%:*}
  Main=${Each##*:}
  if [ $# -gt 0 ]; then
    case " $* " in *" $App "*|*" $Main "*) ;; *) continue ;; esac
  fi
  echo "== $Main"
  "$TA" -w -O2 -I src -I examples/common/src -I "examples/$App/src" "examples/$App/src/$Main.adb" -o "bin/$Main"
done
