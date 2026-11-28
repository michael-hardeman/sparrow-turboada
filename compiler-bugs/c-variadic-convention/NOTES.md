# Convention C_Variadic_N (GNAT), and unknown convention names

Not a bug report: a question of whether TurboAda should add a GNAT convention. Nothing here is applied to
turboada.c. The patches apply to today's turboada.c with `patch -p1` from the TurboAda directory.

## What C_Variadic_N is

GNAT's conventions `C_Variadic_0` to `C_Variadic_16` import a C function declared with `...`. N is the number of
fixed parameters; the Ada parameters after the Nth are passed as the variadic arguments:

```ada
function C_Open (Path : Str; Flags : int; Mode : int) return int
   with Import, Convention => C_Variadic_2, External_Name => "open";   -- int open (const char *, int, ...);
```

Sparrow uses it three times: `open` and `fcntl` in src/os/posix/sparrow-io.adb, and `_open` in
src/os/windows/sparrow-io.adb.

## What TurboAda does today

TurboAda knows the conventions Ada, C, Stdcall, Intrinsic, Assembler, Protected and C_Pass_By_Copy. Any other
name, `C_Variadic_2` or `Bogus_Convention`, is silently ignored (`Apply_Pragma_Convention` returns), so the
import keeps the **Ada** convention. Two effects:

1. **An unconstrained array parameter is passed as Ada passes it**, a fat pointer (data and bounds), not a
   pointer to its data. `main.adb` (and `tests/a_c_variadic_import_passes_a_string_as_its_data.ada`) gets
   `open failed`: the call is `call i32 @open({ ptr, ptr } %fat, i32, i32)`. This is why Sparrow's posix and
   Windows `C_Open` still take `Path : System.Address` (with a comment saying so), unlike the other imports,
   which now take `Str`.
2. **The call is not a variadic call.** It is emitted as `declare i32 @open(ptr, i32, i32)`, a C function of three
   fixed parameters. For scalar and address arguments this matches the variadic call on x86-64 SysV and Windows
   x64 in practice, which is why Sparrow works on Linux. On **arm64 Apple** (AAPCS64 as Apple modified it)
   variadic arguments are passed on the stack, not in registers. There `open`'s mode and `fcntl`'s third
   argument would be read from the stack, garbage, when called through a fixed-parameter declaration. Sparrow
   calls `fcntl (File, F_SETFL, FLAGS + O_NONBLOCK)` and `open (Path, O_WRONLY_CREATE, 8#644#)`, so on macOS arm64
   non-blocking sockets and file permissions are at risk today. **Not verified**: I had no arm64 Mac to run it
   on; it follows from the ABI.

Also: TurboAda's own runtime relies on unknown names being ignored. turboada-runtime.ada line 2525 has
`pragma Import (Llvm, Rt_Time, "__ada_clock");`. `Llvm` is not a convention, so it is the Ada convention.

## The patches

- **`c-variadic.patch`** adds the convention:
  - `C_Variadic_Named_By` recognizes `C_Variadic_0` .. `C_Variadic_16` (any case) and returns N + 1, or 0;
    forward declaration beside `Convention_Named_By`'s.
  - `Convention_Named_By` takes them as `CONVENTION_C`, so parameters pass as C does: an array as its data.
  - `Apply_Pragma_Convention` records N + 1 in a new Symbol field, `variadic_after`.
  - `Emit_Declared_Formals` spells the declaration's type with the first N parameters then `...`:
    `declare i32 @open(ptr, i32, ...)`.
  - The call names that function type, as LLVM requires for a variadic call:
    `call i32 (ptr, i32, ...) @open(ptr %path, i32 %flags, i32 %mode)`.
- **`refuse-unknown-conventions.patch`**: a convention name that is not one TurboAda knows is refused,
  "'Bogus_Convention' is not a convention". RM B.1(11-12) requires the name to be a convention.
- **`runtime-llvm-convention.patch`**: the runtime's `Llvm` becomes `Ada`, which is what it already is. Needed
  with the refusal, or the runtime itself is refused.

Checked here on Linux x86-64: with `c-variadic.patch`, `main.adb` prints `ok` and the IR is as above. With the
refusal and runtime patches, the unknown-convention test is refused, and `C_Variadic_2` is refused too (unless
`c-variadic.patch` is also applied). With all three, the full TurboAda suite showed no regressions beyond the three
`slice_*` tests (bug 8's change, applied at the time), and all 15 Sparrow suites passed with `C_Open` taking
`Str`. That was a run during this session, before turboada.c's
comments were removed and the bug 8 change reverted; the patches were rebuilt against today's file since, and
the repro and tests rechecked, but not the full suite.

## Not handled by the patch

- **Default argument promotions.** C promotes a variadic `float` to `double` and integers narrower than `int` to
  `int`. The patch passes each variadic argument with its own LLVM type, so an Ada `Float` or 8-bit or 16-bit
  integer would be passed wrong. GNAT promotes them. Sparrow passes only `int`.
- **Records by copy or by reference, and access-to-subprogram types** as variadic arguments: untested.
- **Indirect calls.** An access-to-subprogram type with convention `C_Variadic_N` keeps the fixed-parameter call.
- **N greater than the parameter count**: the declaration gets `...` after all the parameters; untested against
  GNAT's behaviour.
- Windows x64 requires a variadic floating-point argument to be passed in both an integer and a vector register.
  LLVM does that given a varargs call, so it should follow, but it is untested.

## Questions to decide

1. **Add C_Variadic_N at all?** It is a GNAT extension, not in the RM. Without it, an Ada program has no
   portable way to call a variadic C function correctly on arm64 Apple. With it, GNAT code using it compiles
   unchanged.
2. **A TurboAda alternative?** For example a TurboAda-named convention, or treating a trailing parameter list
   specially. That gives portability without copying GNAT's spelling, but code written for GNAT would not
   compile.
3. **Refuse unknown convention names?** Independent of 1. It is what the RM asks, and it would have caught this
   in Sparrow at once. But it breaks any code relying on the silent fallback (the runtime's `Llvm`, and
   Sparrow's `C_Variadic_2` unless 1 is done).
4. **Sparrow on macOS arm64**, whatever is decided: if C_Variadic_N is not added, `fcntl` and `open` should be
   looked at there. For example, C wrappers with fixed parameters, or `fcntl` imported once per argument shape.
