# Bug 34: an OUT formal is refused as an IN or IN OUT actual

Open. Sparrow works around it in its tests (`TODO: BUG-34`).

## The behaviour

`main.adb`: `Fill (P : out Pair)` calls `Bump (P (2))`, where `Bump (X : in out Integer)`. Refused:

```
the actual for formal 'X' of mode IN OUT must not be a formal parameter of mode OUT or a subcomponent of one
```

The same happens for an IN formal: `Show (Y)` with `Y : out Integer`.

## What the RM says

- **Ada 83, RM83 6.2(5):** an OUT formal may not be read, except for its bounds and discriminants. Passing it as
  an IN or IN OUT actual reads it, so it is illegal.
- **Ada 95 and later, RM 6.1(18) and 6.4.1(5):** an OUT formal is a variable like any other and may be read. It
  may be an actual of any mode.

## TurboAda is inconsistent here

In default (`Language_Extensions`) mode TurboAda already follows Ada 95 for reading, but not for actuals:

| Use of `Y : out Integer` | Default mode | `-ada83` |
|---|---|---|
| `Z := Y + 1;` | accepted | refused: "a formal parameter of mode OUT may not be read" |
| `Show (Y);` (IN formal) | **refused** | refused (same message) |
| `Bump (Y);` (IN OUT formal) | **refused** | refused |
| `Z := R.all;`, `R : out Ref` of an access type | accepted | refused: "a prefix of an access type must not denote a formal parameter of mode OUT" |

In turboada.c, `Check_Out_Parameter_Is_Not_Read` and `Check_Access_Prefix_Is_Not_An_Out_Parameter` both start
with `if (Language_Extensions) return;`. The actual-parameter checks have no such gate:

- `Check_Actual_Parameter_Variables` (about line 60690): every call.
- The loop-cursor check (about line 51700): a container's cursor operations when the iterated name reaches an
  OUT formal.

## A candidate fix

`fix.patch` (applies to today's turboada.c with `patch -p1`) adds `not Language_Extensions and` to both, the
same gate the read check has. With it:

- `main.adb` prints ` 2`; under `-ada83` it is still refused.
- `tests/an_out_formal_is_an_actual_of_any_mode.ada` (default mode; IN and IN OUT actuals, a component of one)
  passes. It fails today.
- `tests/an_out_formal_is_not_an_in_out_actual_in_ada83.ada` (`-ada83`) passes both ways.

## The conflict with TurboAda's suite

`repro/out_formal_read_is_still_rejected.ada` runs in default mode and expects the refusal: an OUT formal passed
to an IN formal of an access-to-procedure (`F (Y)`). With the patch it compiles, so it fails. Its name ("still
rejected") suggests it was written on purpose when reading was allowed, to keep this refusal. That matters
more than a test written against old behaviour would.

Full suite with the patch: that test is the only regression (11550 of 11555 shared tests pass; the other
failures are the baseline's three debugger tests).

## Ways forward

1. **Keep the refusal** (today). Sparrow keeps its workarounds: a local takes the value in
   tests/src/telemetry_tests.adb (`Parse_Decimal (..., Status, Valid); Result.Status := Status;`), and two
   http_2_checks helpers take `in out` where `out` is meant.
2. **Gate it like the read check** (the patch), and add `-- FLAGS: -ada83` to
   `out_formal_read_is_still_rejected`, or change its expectation.
3. If the refusal in default mode is deliberate, the read check is the inconsistent one: an OUT formal that may
   be read with `Y + 1` but not passed to `Show` is hard to explain to users.

Complications:

- If the refusal is kept for a reason such as copy-in of an uninitialized OUT scalar, note that Ada 95 has the
  same issue for `Z := Y + 1`, which TurboAda already accepts. An uninitialized OUT scalar read is a bounded
  error (RM 13.9.1), not an illegality.
- An IN OUT actual that is an OUT formal of an access or discriminated type is initialized on entry in Ada 95
  (RM 6.4.1(13-15)); the patch only lifts the legality check and does not touch that copy-in.
