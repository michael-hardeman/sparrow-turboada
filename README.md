# Sparrow for TurboAda

A small web stack for Ada, built with [TurboAda](https://github.com/AdaDoom3/TurboAda) (`ta`), for Linux, macOS, FreeBSD and Windows. This is a port of [Sparrow](https://github.com/michael-hardeman/sparrow) for GNAT.

Needs, at run time (Sparrow loads them when the program starts, and says what to update if one is too old):
- OpenSSL 3.0 or later, 4.x included; 4 is used when both are installed. Password hashes are Argon2id from 3.2, and scrypt before it.
- libpq 16 or later, for `Sparrow.Postgres`.
- SQLite 3, for `Sparrow.Sqlite`.
- Valkey 7.2 or later (or Redis 7), when `Sparrow.Valkey` is used.

New here? [GETTING_STARTED.md](GETTING_STARTED.md) builds a hello world in a few minutes.

## Packages

| Package | What it is |
|---|---|
| `Sparrow` | Text and bytes (`Str`, `Str_UTF8`), buffers, numbers, time formats, Base64, percent-encoding, files, environment |
| `Sparrow.Crypto` | OpenSSL: hashes, HMAC, HKDF, AES-GCM, Ed25519/ECDSA/RSA signatures, Argon2id and scrypt passwords, randomness |
| `Sparrow.Json` | A JSON reader with paths and request checks (`Rule_List`), and a streaming writer (`Builder`) |
| `Sparrow.Jwt` | JSON Web Tokens: HS256, and RS256, ES256 and EdDSA with keys from a JWKS; `exp`, `nbf`, `aud` and `iss` checks |
| `Sparrow.Proof_Of_Work` | A captcha without a third party: signed challenges the browser solves with SHA-256, each answer accepted once |
| `Sparrow.Templates` | Mustache templates: sections, partials, HTML escaping |
| `Sparrow.Http` | HTTP/1.1, HTTP/2 and HTTPS server and router; static files, Server-Sent Events, WebSockets, sessions with CSRF tokens, CORS, rate limits, uploads; an HTTP client; request ids, trace context, an access log, metrics and health routes |
| `Sparrow.Telemetry` | Structured logs (text or JSON), Prometheus metrics, OpenTelemetry trace export |
| `Sparrow.Sqlite` | SQLite: rows by name, transactions, migrations, a connection per worker |
| `Sparrow.Postgres` | PostgreSQL over libpq: prepared statements, pipelines, arrays, migrations, a connection per worker |
| `Sparrow.Valkey` | Valkey and Redis: commands, a pool, and session and rate-limit stores shared by every server |
| `Sparrow.S3` | S3 and compatible stores: put, get, delete, presigned URLs, AWS Signature V4 |

## Build

```sh
ta -P sparrow.gpr                         # the library, for Linux
ta -P sparrow.gpr -XSPARROW_OS=macos      # or macos, freebsd, windows (or set SPARROW_OS)
```

An application's project names it with `with "path/to/sparrow.gpr";` (see GETTING_STARTED.md).

## Examples

[`examples/`](examples) is one project with eight programs, each a few hundred lines:

| Example | Shows |
|---|---|
| `rest_service` | A JSON REST API over SQLite, with JWT bearer tokens for writes |
| `static_site` | A static web server: one route, `Sparrow.Http.Folder` |
| `todo_app` | Server-rendered Mustache templates with htmx, SQLite, static assets |
| `blob_game` | A real-time multiplayer arena: a protected world pushed to every player over a WebSocket |
| `forum` | A bulletin board: sealed-cookie sessions, CSRF tokens, Argon2id, live updates over Server-Sent Events |
| `file_drop` | Drag-and-drop uploads streamed to disk, or straight to S3 with presigned URLs |
| `notes_api`, `token_issuer` | A JSON API over PostgreSQL that trusts EdDSA tokens from another service's JWKS |

```sh
cd examples
ta -P examples.gpr && bin/static_site    # then open http://localhost:8080/
```

Run them from `examples/`, where their default paths start. `SITE_ROOT` names another folder to serve in place of an
example's `public`: `SITE_ROOT=/srv/www bin/static_site`. `RELOAD_TEMPLATES=on` makes `todo_app` and `forum` read
their templates again for every page, to edit them without a restart.

## Tests

The suites need a Valkey, a PostgreSQL and an S3 store, which `tests/servers.sh` starts in podman or docker:

```sh
tests/servers.sh    # once; stop them with: podman rm -f sparrow-valkey-test sparrow-postgres-test sparrow-s3-test
tests/run.sh        # builds and runs all 15 suites
```

MIT licensed.
