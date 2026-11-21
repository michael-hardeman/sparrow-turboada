#!/usr/bin/env bash
# Starts each example and checks its main paths with curl; prints one line per check and exits 1 on any failure.
# Postgres checks run only when POSTGRES_URL names a server with a "notes" database.
set -uo pipefail
cd "$(dirname "$0")/../examples" || exit 1
work=$(mktemp -d); pids=()
mkdir "$work/saved"; cp -p ./*.db* "$work/saved/" 2>/dev/null
restore() {
  kill "${pids[@]}" 2>/dev/null; wait 2>/dev/null
  rm -f ./*.db*; cp -p "$work/saved/"* . 2>/dev/null
  rm -rf file_drop/uploads "$work"
}
trap restore EXIT
failed=0

check() { if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: got '$2', want '$3'"; failed=1; fi; }
contains() { if grep -q -- "$3" <<< "$2"; then echo "ok   $1"; else echo "FAIL $1: no '$3' in '${2:0:120}'"; failed=1; fi; }
start() {
  if curl -s -o /dev/null "localhost:$2/"; then echo "FAIL port $2 already in use"; exit 1; fi
  PORT=$2 "${@:3}" ../bin/$1 > "$work/$1.log" 2>&1 &
  pids+=($!)
  for _ in $(seq 50); do curl -s -o /dev/null "localhost:$2/" && return; sleep 0.1; done
}
code() { curl -s -m 5 -o /dev/null -w '%{http_code}' "$@"; }
body() { curl -s -m 5 "$@"; }
tok() { grep -o 'name="csrf_token" value="[^"]*"' "$1" | head -1 | sed 's/.*value="//; s/"//'; }

rm -f todos.db* bookmarks.db*

start hello 18401
check   "hello /"              "$(code localhost:18401/)" 200
check   "hello /hello/ada"     "$(body localhost:18401/hello/ada)" "Hello, ada!"
contains "hello /digest"       "$(body localhost:18401/digest/ada)" fdee430d40bd57deeac186cd9790033d0f06f909a8806e7ce6e717ab7c7d5029

start static_site 18402
check   "static /"             "$(code localhost:18402/)" 200
check   "static /about/"       "$(code localhost:18402/about/)" 200
check   "static /about"        "$(code localhost:18402/about)" 301
contains "static css type"     "$(curl -s -I localhost:18402/style.css)" "text/css"

start rest_service 18403
sleep 0.3
TOKEN=$(grep -o 'token=[^ ]*' "$work/rest_service.log" | cut -d= -f2)
J='Content-Type: application/json'
contains "rest create"         "$(body -X POST localhost:18403/api/bookmarks -H "Authorization: Bearer $TOKEN" -H "$J" -d '{"url":"https://ada-lang.io","title":"Ada"}')" '"id":1'
check   "rest no token"        "$(code -X POST localhost:18403/api/bookmarks -H "$J" -d '{"url":"x","title":"y"}')" 401
contains "rest update"         "$(body -X PUT localhost:18403/api/bookmarks/1 -H "Authorization: Bearer $TOKEN" -H "$J" -d '{"url":"https://ada-lang.io","title":"Ada lang"}')" "Ada lang"
contains "rest search"         "$(body 'localhost:18403/api/bookmarks?q=lang')" "Ada lang"

start todo_app 18404
H='X-Requested-With: htmx'
check   "todo add"             "$(code -H "$H" -X POST localhost:18404/todos -d 'title=write+tests')" 200
check   "todo forbidden"       "$(code -X POST localhost:18404/todos -d 'title=x')" 403
check   "todo toggle"          "$(code -H "$H" -X PATCH localhost:18404/todos/1/toggle)" 200
contains "todo done filter"    "$(body 'localhost:18404/todos?filter=done')" "write tests"
check   "todo delete"          "$(code -H "$H" -X DELETE localhost:18404/todos/1)" 200

start file_drop 18405
X='X-Requested-With: x'
echo hello-drop > "$work/up.txt"
check   "drop upload"          "$(code -H "$X" -F "file=@$work/up.txt" localhost:18405/api/files)" 201
check   "drop download"        "$(body localhost:18405/files/up.txt)" hello-drop
check   "drop delete"          "$(code -H "$X" -X DELETE localhost:18405/api/files/up.txt)" 204

start forum 18406
jar="$work/jar"
body -c "$jar" -b "$jar" localhost:18406/register > "$work/reg.html"
NAME="smoke$RANDOM"
check   "forum register"       "$(code -c "$jar" -b "$jar" -X POST localhost:18406/register --data-urlencode "csrf_token=$(tok "$work/reg.html")" --data-urlencode "name=$NAME" --data-urlencode password=longpassword1)" 303
body -c "$jar" -b "$jar" localhost:18406/boards/1 > "$work/board.html"
check   "forum thread"         "$(code -c "$jar" -b "$jar" -X POST localhost:18406/boards/1/threads --data-urlencode "csrf_token=$(tok "$work/board.html")" --data-urlencode 'title=Smoke' --data-urlencode 'body=[b]bold[/b]')" 303
THREAD=$(body -b "$jar" localhost:18406/boards/1 | grep -o 'href="/threads/[0-9]*"' | grep -o '[0-9]*' | sort -n | tail -1)
contains "forum bbcode"        "$(body -b "$jar" localhost:18406/threads/$THREAD)" "<strong>bold</strong>"
check   "forum members"        "$(code localhost:18406/members)" 200

start blob_game 18407
check   "game /"               "$(code localhost:18407/)" 200
contains "game websocket"      "$(python3 - <<'EOF'
import socket, os
s = socket.create_connection(("127.0.0.1", 18407)); s.settimeout(2)
s.send(b"GET /api/play HTTP/1.1\r\nHost: x\r\nConnection: Upgrade\r\nUpgrade: websocket\r\n"
       b"Sec-WebSocket-Version: 13\r\nSec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\n\r\n")
head = s.recv(4096)
p = b'{"name":"ada"}'; m = os.urandom(4)
s.send(bytes([0x81, 0x80 | len(p)]) + m + bytes(b ^ m[i % 4] for i, b in enumerate(p)))
data = b""
try:
    while len(data) < 200:
        c = s.recv(4096)
        if not c: break
        data += c
except Exception: pass
print(head.split(b"\r\n")[0].decode(), b'"you"' in data)
EOF
)" "101 Switching Protocols True"

start token_issuer 18408 env ISSUER_URL=http://localhost:18408
contains "issuer jwks"         "$(body localhost:18408/.well-known/jwks.json)" '"kty":"OKP"'
ISSUED=$(body -X POST localhost:18408/token -H "$J" -d '{"user":"ada"}' | python3 -c 'import sys, json; print(json.load(sys.stdin)["token"])' 2>/dev/null)
contains "issuer token"        "$ISSUED" "eyJ"

if [ -n "${POSTGRES_URL:-}" ]; then
  start notes_api 18409 env ISSUER_URL=http://localhost:18408 DATABASE_URL="$POSTGRES_URL"
  A="Authorization: Bearer $ISSUED"
  contains "notes create"      "$(body -X POST localhost:18409/api/notes -H "$A" -H "$J" -d '{"text":"smoke note"}')" "smoke note"
  contains "notes list"        "$(body localhost:18409/api/notes -H "$A")" "smoke note"
  check   "notes anon"         "$(code localhost:18409/api/notes)" 401
else
  echo "skip notes_api (set POSTGRES_URL)"
fi

errors=$(cat "$work"/*.log | grep -c ' ERROR ')
check "no ERROR lines in logs" "$errors" 0
[ "$errors" != 0 ] && grep -h ' ERROR ' "$work"/*.log | cut -c1-200 | head -5
exit $failed
