# TurboAda compiler bugs

Found while porting Sparrow to TurboAda 1.6 (`~/dev/ada/TurboAda`, commit 2c2405d). Each numbered folder is a
minimal program: build it with `ta -w main.adb -o main` inside the folder and run `./main`. The first comment of
each `main.adb` gives the expected output. The last column names the workaround in Sparrow, which can be taken
out once the compiler is fixed.

## Wrong code

| # | Bug | Seen as | Workaround in Sparrow |
|---|-----|---------|-----------------------|
| 1 | A `Convention => C` import passes an unconstrained array's bounds as an extra argument, shifting the parameters after it (RM B.3 says a pointer to the first element). Happens with and without `pragma Dynamic_Library`. | `sqlite3_open_v2` failed with "out of memory"; `getaddrinfo` would get the bounds as its service name. | The imports take `System.Address`; an Ada wrapper keeps the `Str` profile (`*_Raw` functions in sqlite, tls, crypto-public_keys; `C_Getaddrinfo` in io-sockets). |
| 2 | In a discriminated record, a discriminant-bounded array that is not the last such component is sized at the discriminant subtype's largest value when the discriminant has a user-defined integer type. | `Sparrow.Json.Document` took 26 MB of stack; STORAGE_ERROR on every JSON request. | `Document.Nodes` is on the heap. |
| 3 | A `Limited_Controlled` extension with discriminants does not evaluate a component's default expression that uses a discriminant (`Items : Arr_Access := new Arr (1 .. N)`); the component is garbage. | Segfault in `Sparrow.Json.Parse`. | `Initialize` allocates `Document.Nodes`. |
| 4 | An array component of a record aggregate is not slid to the component's bounds; CONSTRAINT_ERROR when the value does not start at 1. | Multipart uploads failed with CONSTRAINT_ERROR. | `Sparrow.Strings.Slid` at each aggregate (multipart, sessions, postgres `Define`). |
| 5 | A record with a discriminated protected component, declared in another unit than the protected type, gets too little storage; the next object overwrites the protected object's data. A bare discriminated protected object, or one allocated in its own unit, is fine. | `Sparrow.Http.Streams.Group` in the forum: `Total` read 16#01010101#, CONSTRAINT_ERROR on every post. | `Group` is the protected type itself. |
| 6 | `Ptr'Access`, where `Ptr` is an aliased object of an access type, raises CONSTRAINT_ERROR when `Ptr` is null, as if the prefix were dereferenced. | Resolving any host name raised CONSTRAINT_ERROR. | `getaddrinfo` takes `Result'Address`. |
| 8 | A slice passed to a constrained array subtype parameter is not slid (`F (Data (13..16))` with `Item : Four_Bytes`); CONSTRAINT_ERROR. | `Sparrow.IO.Addresses.Image` raised on every IPv4-mapped address (`::ffff:a.b.c.d`). | `Quad_Image` takes the unconstrained `Byte_Array`. |
| 9 | A positional aggregate as a branch of a conditional expression, assigned to a slice (`Into (1..2) := (if F then (5, 6) else (6, 5))`), raises CONSTRAINT_ERROR. Qualified (`Bytes'(5, 6)`) it works. | Every server failed to start (`Socket_Storage.Encode`). | Qualify each branch aggregate. |
| 11 | In a `Limited_Controlled` extension with a discriminant-sized array component, the components after the array, the array's default value and the object's size are computed as if the parent part were absent: the next component overlaps the array's last 4 bytes, the default is written 4 bytes early, and an allocated object is 4 bytes short. | `Sparrow.Json.Parse` rejected `"abc"` and `12345678` (Text_Length overwritten by the text), raised CONSTRAINT_ERROR on fuzz inputs, and corrupted the heap when the document was allocated (JWKS parsing). | `Document.Text` is on the heap, allocated in `Initialize`. |

## Rejected Ada

| # | Bug | Seen as | Workaround in Sparrow |
|---|-----|---------|-----------------------|
| 7 | With `Image (Long)` and `Image (Integer)` both visible, `Image (Long (X) - 900)` is called ambiguous, though the operand is a `Long` (a converted operand and a literal). | Test programs only. | Qualify the operand: `Image (Long'(Long (X) - 900))`. |
| 10 | A use clause in one unit's body (`use P.Sig` in `P.User`) is also applied in another unit's body compiled with it, so a call there that names a subprogram of both packages is called ambiguous. | Differential tests that compile an old copy of `Sparrow.S3` beside the new one. | Qualify the calls (`Old_Sig.Uri_Encode`); Sparrow itself has no such pair. |
| 12 | A function overloading an enumeration literal of the same package (`type Kind is (Text, ...)` and `function Text (A, B : Integer)`) is not found by a selected call with arguments: `P.Text (1, 2)` resolves to the literal and is rejected. | Differential tests calling `Valkey.Text (Connection, Reply)`. | A renaming of the function in the test; Sparrow's own calls are unselected. |
| 13 | A private type whose full view derives from another (`type Field is new W.Field` in the private part) shows clients the full view's inherited primitives: `P.Is_Null (F)`, where `P.Is_Null` is declared in the visible part, is called ambiguous with the inherited `W.Is_Null`. | Differential tests calling `Postgres.Is_Null`. | None needed: Sparrow calls it only from `Sparrow.Postgres.Queries`, through `Row`. |

## Build

Build folder 14 with `ta -P main.gpr` and folder 15 with `ta -P lib.gpr` instead.

| # | Bug | Seen as | Workaround in Sparrow |
|---|-----|---------|-----------------------|
| 14 | A project build links a main from the units its `.ali` files name in `W` lines, and no unit records its parent. A parent body reached only through a child (`with P.Child`, then a call of `P.Greet`, or a call from `P.Child`'s body) is compiled into `obj/` but left out of the link: `undefined reference to p__greet_...`. | `ta -P sparrow.gpr`: `undefined reference to sparrow__io__close_...` in hello (from `Sparrow.Http.Servers`), and `sparrow__valkey__...` in the forum (from `Sparrow.Valkey.Limits` and `.Sessions`). | An explicit `with` of the parent: `Sparrow.IO` in `Sparrow.Http.Servers`, `Sparrow.Valkey` in `Sparrow.Valkey.Limits` and `.Sessions`, `Sparrow.Jwt` in `Sparrow.Jwt.Key_Sets`. |
| 15 | A child unit's module carries a copy of its parent's body; the copied symbols are `linkonce_odr` except the parent's finalizer, which is defined strongly beside the parent's own. Merging the modules fails: `Linking globals named 'p___fin': symbol multiply defined!`. A parent has a finalizer when it holds a library-level controlled object or an access type to a controlled type (its collection). | `ta -P examples/examples.gpr`, and a static library of Sparrow: `sparrow__sqlite___fin` from `Sparrow.Sqlite.Migrations` and `.Per_Worker` (the collection of `Statement_View`). | None yet: `tools/build.sh` builds each program from source in one compile. |

## Rejected or miscompiled Ada, worked around while porting

Each of these is either unsupported or a front-end bug; the port avoids the construct.

- A generic subprogram that is its own library unit does not see its formals (`Add_Rows` is nested in `Bindings`).
- Object renames in a spec, used from another unit, are not emitted (constants instead).
- A protected type with entries allocated outside its unit lacks its entry table (`New_Pipe`, `New_Mailboxes`
  allocate inside the unit).
- A C import declared in a spec and called from another unit is not declared there (`Floor`, `Ceiling`,
  `Truncation` written in Ada).
- `16 * 2 ** 30` as a record component default raises CONSTRAINT_ERROR (`2 ** 34` works).
- An array of tasks with dynamic bounds never activates; the program hangs (each task is allocated).
- A slice that is a branch of an if or case expression, used as an operand or actual, loses its upper bound (the
  slice is qualified: `Str'(X (A .. B))`).
- A `use` clause in a context clause leaks to client units (`use Interfaces.C` made `long` and `Sparrow.Long`
  ambiguous in clients).
- A child package named through a `use`-visible parent (`use Sparrow.Http; ... Sessions.X`) is not found when the
  whole program is compiled at once, though each unit checks alone.
- A chain of literals joined by `&` sometimes fails to resolve (the first literal is qualified).
- A local whose name matches a `use`-visible overload (`Index`, `Count`, `Image`) makes calls ambiguous.
- A protected component with a parameter's name is rejected.

Not supported at all, by design or not yet: tagged types and interfaces, prefixed calls on untagged types,
`'Unrestricted_Access`, `aliased` parameters, `use all type`, `'Image` of an object, `'Value` of a non-String,
a raise message of a type other than String, `Ada.Directories`, `Ada.Real_Time`.
