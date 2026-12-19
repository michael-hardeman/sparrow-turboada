# Getting started

From nothing to a running web server in Ada: install the tools, make a project, write a handler.

## 1. Install TurboAda

Build TurboAda and put its `ta` on your `PATH`:

```sh
cd TurboAda && make ta     # installs bin-linux/ta and its runtime
export PATH="$PWD/bin-linux:$PATH"
ta --version               # ta 1.6
```

## 2. Install the system libraries

Sparrow loads a few C libraries when a program starts. Install the ones for the packages you use; a web server
needs only OpenSSL.

| Package | Library |
|---|---|
| `Sparrow.Http`, `Sparrow.Crypto`, `Sparrow.Jwt`, `Sparrow.Proof_Of_Work`, `Sparrow.Valkey`, `Sparrow.S3` | OpenSSL 3.0 or later, or 4.x |
| `Sparrow.Postgres` | libpq 16 or later |
| `Sparrow.Sqlite` | SQLite 3 |

| System | Command (all three) |
|---|---|
| Debian, Ubuntu | `sudo apt install libssl3 libpq5 libsqlite3-0` |
| Fedora | `sudo dnf install openssl-libs libpq sqlite-libs` |
| Arch | `sudo pacman -S openssl postgresql-libs sqlite` |
| macOS (Homebrew) | `brew install openssl@4 libpq sqlite` |

## 3. Make a project

```
hello/
  hello.gpr
  src/hello.adb
  src/hello_pages.ads
  src/hello_pages.adb
```

`hello.gpr` names Sparrow's project file, wherever Sparrow is:

```ada
with "../sparrow-turboada/sparrow.gpr";

project Hello is
   for Source_Dirs use ("src");
   for Object_Dir  use "obj/" & Sparrow.OS;
   for Exec_Dir    use "bin";
   for Main        use ("hello.adb");
   for Create_Missing_Dirs use "True";
end Hello;
```

## 4. Write the server

A handler is a procedure that reads the request and fills in the response. It lives in a package, not inside
the main procedure, so that the router can keep a pointer to it.

`src/hello_pages.ads` and `src/hello_pages.adb`:

```ada
with Sparrow.Http; use Sparrow.Http;

package Hello_Pages is
   procedure Greet (Request : Http_Request; Response : in out Http_Response);
end;
```

```ada
with Sparrow; use Sparrow;

package body Hello_Pages is

   procedure Greet (Request : Http_Request; Response : in out Http_Response) is
      NAME : constant Str_UTF8 := Parameter_Text (Request, "name");
      begin
         Send (Response, OK, "Hello, " & NAME & "!");
      end;

end;
```

`src/hello.adb`:

```ada
with Hello_Pages;
with Sparrow;      use Sparrow;
with Sparrow.Http; use Sparrow.Http;

procedure Hello is
   Routes : Router (Capacity => 8);
   begin
      Add (Routes, Get, "/hello/:name", Hello_Pages.Greet'Access);
      Run (From_Environment, Routes);   -- until Ctrl-C
   end;
```

- `Router (Capacity => 8)` holds up to 8 routes; one more raises `Too_Many_Routes` when the program starts.
  `:name` captures a path segment, read back with `Parameter_Text`.
- `Str` is bytes and `Str_UTF8` is text, both arrays of Sparrow's own `Char`. Their string literals need
  `use Sparrow`: without it, `"/hello/:name"` is refused ("the character literal '/' of 'Char' is not directly
  visible here").
- `Run` serves until Ctrl-C (or SIGTERM), then lets requests in flight finish.

## 5. Build and run

```sh
ta -P hello.gpr
bin/hello
```

```
2026-11-28T16:45:58.567Z INFO    server started address=127.0.0.1 port=8080 reactors=16 workers=8 ...
```

In another terminal:

```sh
$ curl localhost:8080/hello/ada
Hello, ada!
```

Each request gets one log line, with an id that is also sent back as `X-Request-Id`:

```
2026-11-28T16:45:59.570Z INFO    request request_id=edbe510e… method=GET path=/hello/ada status=200 bytes=11 ms=0.120 client=127.0.0.1
```

`PORT=3000 bin/hello` listens elsewhere; `HOST=0.0.0.0` accepts other machines. gzip compression and HTTP/2 are on
already (HTTP/2 over TLS once the server has a certificate, and over plain TCP for clients that ask for it).

## 6. Next

- [`examples/`](examples): eight complete programs. `rest_service` is the place to start for a JSON API
  (`Fail_Json`, `Parse_Json`, rules, `Sqlite.Per_Worker`), `notes_api` for PostgreSQL (`Postgres.Per_Worker`),
  `todo_app` for templates, `forum` for sessions and CSRF.
- The package specs in [`src/`](src) are the full reference.

Behind a proxy (Caddy, nginx, a load balancer), set `BEHIND_PROXY=on`, or every request seems to come from the proxy:
`Client_Address`, `Per_Client` rate limits and the access log then use the address the proxy put last in
`X-Forwarded-For`. Leave it off when clients can reach the server directly, since they could claim any address.

While developing, `Load_Directory (..., Reload => True)` reads templates again for every page.

Ready for production: serve HTTPS, and put the secrets (`SESSION_SECRET` and the like) in the environment rather
than in the source.
