# TurboAda compiler bugs

Found while porting Sparrow to TurboAda 1.6 (`~/dev/ada/TurboAda`, commit 2c2405d). Each folder is a minimal
program: build it with `ta -w main.adb -o main` inside the folder and run `./main` (the project-build bugs say
which `.gpr` to build). The first comment of each `main.adb` gives the expected output.

Fixed bugs are in `fixed/`, each with a regression test in TurboAda's `repro/` (TurboAda branch `bugfix`). The
open ones stay here: 8, 34 and 46, each with a `NOTES.md` (the RM rules, how TurboAda behaves and why, the
conflicts with TurboAda's own tests, the ways forward), a candidate `fix.patch` against today's turboada.c, and
`tests/` in TurboAda's repro format. `c-variadic-convention/` is not a bug but a proposal: GNAT's `C_Variadic_N`
convention, and refusing unknown convention names, with patches and notes.
`47-deferred-constant-as-generic-default/` is open too, so far only its repro.

The last column of each table says what Sparrow does now: the original code restored once the compiler was
fixed, or the workaround kept where it reads better.

## Wrong code

| # | Bug | Seen as | Sparrow now |
|---|-----|---------|-----------------------|
| 1 | A `Convention => C` import passes an unconstrained array's bounds as an extra argument, shifting the parameters after it (RM B.3 says a pointer to the first element). Happens with and without `pragma Dynamic_Library`. | `sqlite3_open_v2` failed with "out of memory"; `getaddrinfo` would get the bounds as its service name. | Restored: imports take `Str` (sqlite, tls, crypto, postgres, IO). `C_Open` keeps `System.Address`: it is `C_Variadic_2`, a GNAT convention TurboAda does not have. `C_Stat`/`C_Opendir` keep addresses: Sparrow_Platform cannot see `Str`. |
| 2 | In a discriminated record, a discriminant-bounded array that is not the last such component is sized at the discriminant subtype's largest value when the discriminant has a user-defined integer type. | `Sparrow.Json.Document` took 26 MB of stack; STORAGE_ERROR on every JSON request. | Restored: `Document` is a plain limited record again. |
| 3 | A `Limited_Controlled` extension with discriminants does not evaluate a component's default expression that uses a discriminant (`Items : Arr_Access := new Arr (1 .. N)`); the component is garbage. | Segfault in `Sparrow.Json.Parse`. | Restored with 2. |
| 4 | An array component of a record aggregate is not slid to the component's bounds; CONSTRAINT_ERROR when the value does not start at 1. | Multipart uploads failed with CONSTRAINT_ERROR. | Restored: no `Slid` at the aggregates. |
| 5 | A record with a discriminated protected component, declared in another unit than the protected type, gets too little storage; the next object overwrites the protected object's data. A bare discriminated protected object, or one allocated in its own unit, is fine. | `Sparrow.Http.Streams.Group` in the forum: `Total` read 16#01010101#, CONSTRAINT_ERROR on every post. | Kept: `Group` as the protected type itself reads better. |
| 6 | `Ptr'Access`, where `Ptr` is an aliased object of an access type, raises CONSTRAINT_ERROR when `Ptr` is null, as if the prefix were dereferenced. | Resolving any host name raised CONSTRAINT_ERROR. | Restored: `getaddrinfo` takes `Hints'Access, Result'Access`. |
| 8 | A slice passed to a constrained array subtype parameter is not slid (`F (Data (13..16))` with `Item : Four_Bytes`); CONSTRAINT_ERROR. | `Sparrow.IO.Addresses.Image` raised on every IPv4-mapped address (`::ffff:a.b.c.d`). | Kept, with its `TODO: BUG-8`: the fix regresses repro/slice_conv, slice_dynce and slice_statce, pending a decision. |
| 9 | A positional aggregate as a branch of a conditional expression, assigned to a slice (`Into (1..2) := (if F then (5, 6) else (6, 5))`), raises CONSTRAINT_ERROR. Qualified (`Bytes'(5, 6)`) it works. | Every server failed to start (`Socket_Storage.Encode`). | Restored: the branch aggregates are unqualified. |
| 11 | In a `Limited_Controlled` extension with a discriminant-sized array component, the components after the array, the array's default value and the object's size are computed as if the parent part were absent: the next component overlaps the array's last 4 bytes, the default is written 4 bytes early, and an allocated object is 4 bytes short. | `Sparrow.Json.Parse` rejected `"abc"` and `12345678` (Text_Length overwritten by the text), raised CONSTRAINT_ERROR on fuzz inputs, and corrupted the heap when the document was allocated (JWKS parsing). | Restored with 2. |
| 22 | An `External_Name` given as a named string constant (`External_Name => Names.ABS_FUNCTION`, or a local constant) is ignored: the import links to its Ada name, `undefined reference to _ada_main__c_abs`. A literal works. | Sparrow_Platform names the stat, opendir and readdir symbols per system (macOS on x86-64 needs `stat$INODE64`). | Kept: each system's symbol names in its own body is the clearest place for them. |
| 27 | A conditional expression whose chosen branch is a slice can yield the whole array: `(if Last = 0 then Plain else Plain (1..Last))` has length 8 for `Plain (1..6)`, and so does `(if Valid then Plain (1..Last) else "invalid")` passed straight to a String parameter. | Found checking `Sparrow.Crypto.Open` after the Crypto merge; the forum's BBCode tag head `(if EQUALS = 0 then NAME else NAME (NAME'First..EQUALS - 1))` has this shape, so `[url=...]` tags lost their name. | Restored: the forum's BBCode `HEAD` is the conditional slice. |
| 30 | A protected object whose private part has an array sized by its discriminant, as a component of a record with a discriminant (`Holder (Size) is record Guard : Gate (Size); end record`), crashes any protected call ("Segmentation fault"); in Sparrow's Valkey pool the entry call spun forever in `__ada_lock_word`. | Sparrow.Valkey pools: every With_Connection (Valkey sessions and rate limits) hung, before and after the database merge. | Restored: `Guard : Lender (Size)` inline. |
| 32 | A real literal is not rounded to the nearest double: `1.5E300` is 16#7E41EB2D6600583F#, where `Long_Float'Value ("1.5E300")` (and strtod) give ...835; `1.0E-7` and `123456.789` are off too. | json_tests: the builder wrote 1.5e300 as 1.500000000000003e300 (the shortest text that reads back as the miscompiled literal). | Restored: the tests use real literals. |
| 33 | A container element iterator over a protected function's result, `for T of P.Get loop`, runs zero times or raises Constraint_Error; the same loop over an ordinary function that returns `P.Get` iterates. | telemetry_tests: the stand-in collector's bodies read back empty, so no exported span was found. | Restored: `for Text of Collector.Bodies`. |
| 36 | A conditional expression that is an operand of an operator, `V - (if High then 2 ** 32 else 0)` with V a 64-bit Long, has its branch cut to 32 bits: 2 ** 32 becomes 0 and nothing is subtracted. Small branches (5) are right; `Long'(if ...)` is right. | postgres_tests: int4 columns read -100000 as 4294867296 (Postgres's binary int4 decoding). | Restored: `Signed_Word`'s conditional is unqualified. |

## Rejected Ada

| # | Bug | Seen as | Sparrow now |
|---|-----|---------|-----------------------|
| 7 | With `Image (Long)` and `Image (Integer)` both visible, `Image (Long (X) - 900)` is called ambiguous, though the operand is a `Long`. Any operator call as the operand does it, without a conversion or a literal: `Image (X + X)` with `X : Long` (`operator.adb`). | Test programs; in the root-package merge, `Sparrow.Image (Long (Now) + Long (Lifetime))` in `Sparrow.Jwt` and `Sparrow.Image (abs MICROS mod 1000 + 1000)` in `Sparrow.Logs`. | Restored: the qualifications are gone (Telemetry's `Image` calls). |
| 10 | A use clause in one unit's body (`use P.Sig` in `P.User`) is also applied in other units compiled with it: in another body a call naming a subprogram of both packages is called ambiguous; in a client (`hides-function/`) a type made visible by the leaked clause hides a use-visible function of the same name, reported as "'Parameter' is declared at line N but is hidden at this point". | Differential tests that compile an old copy of `Sparrow.S3` beside the new one. After the HTTP merge, `with Sparrow.Http; use Sparrow.Http;` then `Parameter (Request, "name")` fails, because the crypto bodies say `use Sparrow.Crypto.Libcrypto`, which declares `type Parameter`. | Restored: `Ossl_Parameter` is `Parameter` again. |
| 12 | A function overloading an enumeration literal of the same package (`type Kind is (Text, ...)` and `function Text (A, B : Integer)`) is not found by a selected call with arguments: `P.Text (1, 2)` resolves to the literal and is rejected. | Differential tests calling `Valkey.Text (Connection, Reply)`. | Restored: the tests call `Valkey.Get` directly. |
| 13 | A private type whose full view derives from another (`type Field is new W.Field` in the private part) shows clients the full view's inherited primitives: `P.Is_Null (F)`, where `P.Is_Null` is declared in the visible part, is called ambiguous with the inherited `W.Is_Null`. | Differential tests calling `Postgres.Is_Null`. | None was needed. |
| 21 | An address clause in a body or subunit is rejected unless that compilation unit itself names System in a with clause; the spec's `with System`, which applies to its body and subunits (RM 10.1.2), is not counted: "an address clause requires a with clause naming SYSTEM to apply to this compilation unit". | Sparrow.IO's body as a subunit of the root body, whose spec says `with System`. | Restored: the subunits no longer with System. |
| 16 | `private with` (RM 10.1.2(4.2)) is not accepted: "PRIVATE may be written only on a child unit". A public spec cannot name a private sibling even in its private part. | Merging Sparrow's HTTP packages: `Sparrow.Http`'s private part cannot use hidden internal packages, so their types (the parser's request head, the request limits) move into `Sparrow.Http` itself. | Kept: the consolidated package layout needs no `private with`. |
| 18 | A call is resolved to the wrong overload when one actual is a subprogram's `'Access`: with `Core.Add (Total, Amount)` and `Routes.Add (This, Pattern, Action)` both use-visible, `Add (R, "/x", Pages.Show'Access)` picks `Core.Add` and is rejected ("more values than there are formal parameters"). With `null` for the actual it resolves. | Every example after the root merge: `Add (Routes, Get, "/x", Handler'Access)` with `Sparrow.Add (access Atomic_Count, Long)` visible. | Kept: `Atomic_Add` and the like are clearer names. |
| 26 | A call through an expanded name, `P.Post ("x")`, resolves `Post` to an enumeration literal of P instead of P's procedure `Post (Text : String)`: "this prefix has type 'Method', which is not an array, a subprogram, or an entry, so it cannot take arguments". The direct name (after `use P`) resolves. | `Http.Post (Url, ...)` from Sparrow.Open_Telemetry, after the client joined Sparrow.Http, whose `Method` type has the literal `Post`. | Restored: `Http.Post (...)`. |
| 29 | A call of an overloaded function under a dereference, `Sum (To_View (Item'Address).all)` with two Unchecked_Conversion instances named To_View, is not resolved by the type the enclosing call needs: "actual parameter is not of the type of formal 'This'". | Merging Sparrow.Templates.Bindings into Sparrow.Templates, whose body has its own To_View (to a Library). | Kept: `To_Set` is the clearer name. |
| 31 | A catenation of a string literal and a component, `Size ("h" & Hi)`, is not resolved by the formal's type when it is an actual parameter: "actual parameter is not of the type of formal 'Source'". As an initial value (`X : constant Str := "h" & Hi`) it compiles. | Porting the unit tests, whose UTF-8 literals become `"h" & Char'Val (16#C3#) & ...`. | Restored in 50 files. Kept where Ada needs it: a conversion's operand (RM 4.6(7)) and `Append (..., Str'("<br>"))`. |
| 34 | An OUT formal, or a component of one, passed as an IN OUT actual is refused: "the actual for formal 'X' of mode IN OUT must not be a formal parameter of mode OUT or a subcomponent of one". OUT parameters are readable variables since Ada 95. | telemetry_tests: `Parse_Decimal (..., Result.Status, Valid)` where Result renames a component of an OUT array. | Kept, with its `TODO: BUG-34`: still open. |
| 35 | A limited object initialized by a function call, `X : P.T := P.Make (7);`, is refused: "object of a limited type cannot be initialized". Legal since Ada 2005 (built in place); for a limited type with unknown discriminants it is the only way to declare an object, so such a type cannot be used at all. | postgres_tests: `Reading : Result_Reader := Reader (Db, Result);`, how rows reach a template. | Restored: `Result_Reader` is `(<>) limited private`. |

## Accepted illegal Ada

| # | Bug | Seen as | Sparrow now |
|---|-----|---------|-----------------------|
| 17 | A public spec may `with` a private child of its parent, or a descendant of one (RM 10.1.2(8) allows only bodies and private descendants). A main that does the same is rejected, correctly. | `Sparrow.Http.Servers` and `Sparrow.Http.Compression.Pool` kept compiling after `Sparrow.IO` and `Sparrow.Deflate` became private. | None was needed. |

## Build

Build `fixed/14-*` with `ta -P main.gpr` and `fixed/15-*` with `ta -P lib.gpr` instead.

| # | Bug | Seen as | Sparrow now |
|---|-----|---------|-----------------------|
| 14 | A project build links a main from the units its `.ali` files name in `W` lines, and no unit records its parent. A parent body reached only through a child (`with P.Child`, then a call of `P.Greet`, or a call from `P.Child`'s body) is compiled into `obj/` but left out of the link: `undefined reference to p__greet_...`. | `ta -P sparrow.gpr`: `undefined reference to sparrow__io__close_...` in hello (from `Sparrow.Http.Servers`), and `sparrow__valkey__...` in the forum (from `Sparrow.Valkey.Limits` and `.Sessions`). | Restored: the extra parent withs are gone. |
| 15 | A child unit's module carries a copy of its parent's body; the copied symbols are `linkonce_odr` except the parent's finalizer, which is defined strongly beside the parent's own. Merging the modules fails: `Linking globals named 'p___fin': symbol multiply defined!`. A parent has a finalizer when it holds a library-level controlled object or an access type to a controlled type (its collection). | `ta -P examples/examples.gpr`, and a static library of Sparrow: `sparrow__sqlite___fin` from `Sparrow.Sqlite.Migrations` and `.Per_Worker` (the collection of `Statement_View`). | Restored: `NULL_STR_UNBOUND` is a deferred constant. |
| 23 | In a project build, a child body that reads a composite constant of its parent's private part (`NONE : constant Pair := (1, 2);`) refers to it in its module without declaring it, when the parent's unit is compiled first: `ta: error: IR parse (obj/p-c.ll): use of undefined value '@p__none'`. A visible-part constant works. | `ta -P examples/examples.gpr` after Sparrow.IO moved into the root's private part: `@sparrow__io__no_error` from Sparrow.Client. | Restored: `IO.NO_ERROR` and `Http.PREFACE` are constants again. |
| 24 | In a project build, a subunit that calls a C import declared in its parent body refers to the symbol without declaring it: `ta: error: IR parse (obj/p-magnitude.ll): use of undefined value '@abs'`. | `ta -P`: Sparrow.IO.Poll (src/os/linux) calling `read`/`write`/`signal` imported in the IO body. | Restored: the Poll subunits use the parent body's imports. |
| 25 | In a project build, a subunit's module only declares the runtime subprograms it calls (Interfaces.C.Strings.Value); the parent body's module defines them `linkonce_odr`. The program link merges modules in source order with LLVMLinkModules2, which copies a linkonce body only if something already linked calls it, so when the subunit's source directory comes later the bodies are dropped: `undefined reference to interfaces__c__strings__value_...`. | `ta -P examples/examples.gpr`: src/os/posix/sparrow-io.adb is listed after src/sparrow.adb. | Kept: `From_C` serves as well as Interfaces.C.Strings. |
| 28 | A project build orders each with clause by the named unit's body: Q's spec withs P and P's body withs Q, which is legal (each needs only the other's spec), but `ta -P` reports "the sources around 'p.adb' depend on each other in a cycle, which a library that records one compilation time per unit cannot order". A one-file build runs it. | Folding Sparrow.Open_Telemetry, whose body withs Sparrow.Http, into Sparrow.Telemetry, which Http's spec withs. | Kept: the exporter in Sparrow.Http is the right layering. |
| 19 | A one-file build (`ta main.adb -o main`) compiles the bodies of the units the main reaches but not their subunits: a body stub `function Text return String is separate;` links as `undefined reference to p__text_...`. Naming the subunit as another input (`ta main.adb p-text.adb`) links. | Sparrow.IO's body became a subunit of the root body, one per operating system (`src/os/posix/sparrow-io.adb` and its own subunit `Poll`); every example failed to link. | None was needed. |
| 20 | A project build (`ta -P`) leaves a unit out of the link when only a subunit names it in a with clause: `with Text_IO; separate (P) procedure Hello` gives `undefined reference to text_io__put_line_...`. | Found while checking whether bug 19 also happens under `-P` (it does not). | None was needed. |

## Found while removing the workarounds (all but 46 fixed)

| # | Bug | Seen as | Sparrow now |
|---|-----|---------|-------------|
| 37 | Bug 10's fix took back a parent body's use clauses before compiling its subunits, which are compiled in the parent body's context (RM 10.1.3(6)). | A clean `ta -P sparrow.gpr`: "undefined identifier 'Unsigned_8'" in the posix IO subunit. | Nothing to change. |
| 38 | A catenation of literals and components of a non-Character type (`"ab" & LF`) as a branch of a conditional expression was typed String, not the conditional's type (RM 4.5.7). | Removing the bug-31 qualifications. | Unqualified. |
| 39 | A catenation actual was resolved without its formal's type when a literal homonym was visible, and the wrong overload chosen or none. | Removing the bug-31 qualifications (`Send_Event`, `Append`). | Unqualified. |
| 40 | A child module did not declare an object of a package nested in its parent's private part: "use of undefined value". | `@sparrow__io__no_error` after restoring `NO_ERROR`. | `IO.NO_ERROR` is a constant. |
| 41 | Bug 14 across projects: with the parent's project already built, a parent body reached only through a child was left out of the link. Build `lib/` then `app/`. | The tests' link: `undefined reference to sparrow__http__gzip__crc_32_...`. | Nothing to change. |
| 42 | A catenation of a literal and an aggregate, `"1;" & (1..300 => 'e')`, was refused or typed String, not the formal's type. | server_checks lines 80, 140, 404. | Unqualified. |
| 43 | A universal value of a record aggregate's component, given or from the default by `<>`, was computed at Integer's width: `16 * 2 ** 30` raised CONSTRAINT_ERROR. | `Request_Limits.Max_Streamed_Length`. | `16 * 2 ** 30` again. |
| 44 | A protected type with entries, allocated in another unit of a project build, left that unit referring to an undeclared entry table: "use of undefined value '@__prot.q__box.entries'". Build with `ta -P t.gpr`. | `New_Mailboxes` and `New_Pipe` allocated in their own unit. | `new Mailbox_Array (...)`, `new Body_Pipe` at the call sites. |
| 45 | An array of tasks with dynamic bounds created and activated none of its tasks; the first entry call hung. | The server's worker and reactor tasks were each allocated. | `array (1..Settings.Workers) of Worker`. |
| 46 | `procedure Add is new P.Add (R);` is refused: "'Add' is hidden within its own declaration". `P.Add` names P's generic child by selection, a different entity. Open. | Probing the templates workaround. | Not used by Sparrow. |
| 47 | A deferred constant of an unconstrained array type, used as a generic formal object's default, is read as its value where its address is: the instance gets invalid IR, "global variable reference must have pointer type". Passing the constant as the actual works. Open. | Adding `Postgres.Per_Worker`, whose `Steps` defaults to `NO_STEPS`. | `NO_STEPS` is completed in the visible part of sparrow-postgres.ads and sparrow-sqlite.ads (`TODO: BUG-47`). |

## Worked around while porting, without a numbered repro

Each was rechecked; the ones that still happen became numbered bugs above.

- A generic subprogram that is its own library unit does not see its formals: no longer happens. `Add_Rows`
  stays nested in Templates, which fits the consolidated packages.
- A C import declared in a spec and called from another unit is not declared there: no longer happens. `Floor`,
  `Ceiling` and `Truncation` import libm again (TurboAda has no `'Floor` attribute, which the GNAT original
  used).
- A protected type with entries allocated outside its unit: bug 44.
- `16 * 2 ** 30` as a component default: bug 43.
- An array of tasks with dynamic bounds: bug 45.
- Older notes, not rechecked: object renames in a spec, used from another unit, are not emitted; a child package
  named through a `use`-visible parent is not found when the whole program is compiled at once; a local whose
  name matches a `use`-visible overload makes calls ambiguous; a protected component with a parameter's name is
  rejected.

Not supported at all, by design or not yet: tagged types and interfaces, prefixed calls on untagged types,
`'Unrestricted_Access`, `aliased` parameters, `use all type`, `'Image` of an object, `'Value` of a non-String,
a raise message of a type other than String, `Ada.Directories`, `Ada.Real_Time`.
