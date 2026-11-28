# Bug 8: a slice passed to a constrained array formal is not slid

Open: the fix conflicts with tests in TurboAda's own suite, so it needs a decision on TurboAda's intended
semantics. The fix was reverted from turboada.c; it is kept here as `fix.patch`.

## The behaviour

`main.adb`: `Sum (DATA (13..16))`, where `Sum (Item : Four)` and `Four` is `Bytes (1..4)`.

- Today's compiler: `Unhandled exception: CONSTRAINT_ERROR`.
- With `fix.patch`: ` 10`.

## What the RM says

- **Ada 83, RM83 6.4.1(3):** for a constrained array formal, the actual must have the formal's bounds. Same
  length but other bounds (`13..16` against `1..4`) raises CONSTRAINT_ERROR.
- **Ada 95 and later, RM 6.4.1(10-11) with 4.6(37-38):** an IN or IN OUT actual is converted to the formal's
  subtype, and an array conversion slides. Only the lengths must agree; `DATA (13..16)` arrives with bounds
  `1..4`. CONSTRAINT_ERROR only when the lengths differ. OUT and IN OUT copy back through the same sliding.

TurboAda applies the Ada 83 rule in every mode, including its default (`Language_Extensions`) mode.

## The conflict with TurboAda's suite

Three tests from the original suite have no `-- FLAGS: -ada83` line, so they run in default mode, and they
assert the Ada 83 rule:

| Test | Case that expects CONSTRAINT_ERROR |
|---|---|
| `repro/slice_statce.ada` | `Zap (V (2 .. 5))` and `Look (V (2 .. 5), ...)`, formals of `String4 = String (1 .. 4)` |
| `repro/slice_dynce.ada` | `dyn-shift` (dynamic bounds), `pk-shift` (packed `Bits4`), `entry-shift` (an entry call) |
| `repro/slice_conv.ada` | `dynpfx-shift` and `dynpfx-static-shift`: `Server.Nab (D (K .. K + 3))`, `Server.Nab (D (2 .. 5))` |

With the patch each prints `...: no CE WRONG` for those cases; every other case in them still passes, including
the wrong-length cases. They also show TurboAda's intended route to sliding: an explicit conversion,
`Zap (String4 (V (K .. K + 3)))`, slides and passes (`conv-slide`).

Nothing else in the suite changes: with the patch the full suite had exactly these 3 regressions; without it,
none.

## What the patch does

`fix.patch` applies to today's turboada.c (`patch -p1` from the TurboAda directory). It adds two functions:

- `Emit_Formal_Conformance_Check`: in `Language_Extensions` mode it compares the actual's and the formal's
  lengths; under `-ada83` it calls the old `Emit_Endpoints_Differ_Check` (bounds must match).
- `Static_Ranges_Conform`: the same rule for bounds known at compile time.

It routes the five places that checked a constrained array actual through them: the static slice check and the
static array check in `Emit_Static_Array_Conformance_Check`, the dynamic check after it, the fat-pointer check
in `Emit_Fat_Actual_Conformance_Check`, and the check at about line 77768. The data is already passed by
reference with the formal's bounds, so no copy is needed; only the check changes.

## Tests

In `tests/`, TurboAda repro format:

- `array_actuals_slide_to_constrained_formals.ada`: default mode. IN, IN OUT, OUT, a dynamic slice, an entry
  call slide; a length mismatch still raises. Fails today, passes with the patch.
- `array_actuals_keep_bounds_in_ada83.ada`: `-ada83`. Equal bounds pass; other bounds raise. Passes both ways.

## Ways forward

1. **Keep Ada 83 semantics** (today's state). Sparrow keeps its workaround: `Quad_Image` takes the
   unconstrained `Byte_Array` and is wrapped in `Slid` (src/sparrow.adb, `TODO: BUG-8`). Users write an
   explicit conversion to slide.
2. **Ada 95 sliding in default mode, Ada 83 under `-ada83`** (the patch). Then the three tests change, either:
   - **flags:** add `-- FLAGS: -ada83` to them, so they keep testing the Ada 83 rule. Smallest change, but default
     mode then only has the new test checking "lengths differ raises";
   - **split:** an `-ada83` copy of each as is, plus a default-mode copy expecting sliding. Keeps all coverage;
   - **flip:** keep them in default mode and change the shifted cases to expect sliding.
3. **A separate switch** for parameter sliding, independent of `-ada83`. Possible, but the compiler already
   splits other Ada 83 / Ada 95 differences on `Language_Extensions` alone (aggregate sliding, bug 4; reading
   OUT formals, bug 34), so this would be a new kind of switch.

Complications to weigh:

- The tests read as deliberate. Each case is labelled `CE ok` / `no CE WRONG`, and they test both an implicit
  shift (expects CE) and the explicit conversion (expects sliding). That suggests the Ada 83 rule was chosen,
  not overlooked. Only the author can say whether it was kept on purpose for default mode.
- Bug 4 (aggregate components slide) was fixed the Ada 95 way in default mode. Keeping parameters at Ada 83
  makes the two inconsistent: an aggregate component slides, a parameter does not.
- Ada 95+ code (Sparrow, GNAT-tested libraries) relies on parameter sliding and gets a run-time
  CONSTRAINT_ERROR, not a compile error. Each case is found only when it runs.
