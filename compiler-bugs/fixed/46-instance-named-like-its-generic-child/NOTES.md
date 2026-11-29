# Bug 46: an instance named like the generic it selects is refused (fixed: fix.patch landed)

Fixed by fix.patch: default mode accepts it, `-ada83` refuses it. Sparrow does not use this form; found while probing the templates workaround.

## The behaviour

`main.adb` (a library generic child `P.Add`) and `tests/an_instance_may_name_its_generic_by_selection.ada` (the
generic in a nested package, one file):

```ada
procedure Add is new P.Add (R);
```

is refused: "'Add' is hidden within its own declaration and denotes nothing here", pointing at `P.Add`. The
same instance named `Add_R` compiles and runs. GNAT accepts it.

## What the RM says

The two Adas differ here.

- **Ada 83, RM83 8.3(16):** within a generic instantiation that declares a subprogram, *every* declaration with
  the same designator is hidden, not only the new one. So `P.Add` is illegal there, even though it selects
  another entity. ACATS `bc3001d` (an Ada 83 test, run under `-ada83`) checks exactly this. Line 52,
  `PROCEDURE GEN_TYPE IS NEW BC3001D.GEN_TYPE (INTEGER);`, is marked `-- ERROR: NAME IN SELECTOR (GEN_TYPE)`. So
  are `BC3001D.F` and `FF.F1` as actuals of instances named `F` and `F1`.
- **Ada 95 and later, RM 8.3(16):** a declaration is hidden from all visibility until the end of the
  declaration. Only the new `Add` is hidden. `P.Add` selects P's generic, another entity, and is legal. GNAT
  accepts it.

TurboAda applies the Ada 83 rule in every mode, including default mode.

## Why TurboAda refuses it

The check is textual, not by entity. `Check_Designator_Not_Denoted` (turboada.c, about line 63275), through
`Node_Denotes_Designator`, rejects any name spelled like the new declaration's designator. For a selected
name it does this when the extent is `HIDING_ALSO_BY_SELECTION`: the selector alone is compared,
`Slices_Match (node->selected.selector, designator.identifier)`, whatever the prefix.

The callers choose the extent per construct (about line 65700):

| Construct | Name checked | Extent |
|---|---|---|
| subprogram renaming | the renamed name | `HIDING_DIRECT_ONLY`: `procedure Add (...) renames Q.Add;` is accepted |
| subprogram spec | parameters, return type | `HIDING_ALSO_BY_SELECTION` |
| entry declaration, accept | index constraints, parameters | `HIDING_ALSO_BY_SELECTION` |
| subprogram instantiation | the generic name | `HIDING_ALSO_BY_SELECTION`: this bug |
| subprogram instantiation | the actuals | `HIDING_ALSO_BY_SELECTION` |

So the renaming and the instantiation treat the same shape differently.

## A candidate fix

`fix.patch` (applies to today's turboada.c with `patch -p1`): in `Language_Extensions` mode, check the
instantiation's generic name with `HIDING_DIRECT_ONLY`, as the renaming does; under `-ada83`, keep
`HIDING_ALSO_BY_SELECTION`. The same Ada 83 / default-mode split as bugs 8 and 34.

Checked:

- The test prints ` 7` and ` 9`; `main.adb` prints ` 7`.
- `bc3001d` under `-ada83` still gets its line-52 error. A first version of the patch, without the `-ada83`
  case, lost that error and failed `bc3001d` (6 of its 7 errors).
- The case the check exists for, inside package P `procedure H is new P.H;`, is still refused in default mode,
  by ordinary name resolution: "nothing named 'H' is declared at this point in package 'P'". Today that line
  also gets the hidden-name error.
- Full suite: no regressions. One run reported `debug/taskdie-gdb` ("the doomed thread never exited"). It passed
  3 of 3 times when run alone with the patched compiler, so it is flaky under load, not caused by this.

## Complications

- Only the generic name is relaxed. In default mode the actuals are still checked the Ada 83 way, and so are a
  subprogram spec's parameters and return type: `procedure Add is new G (Other.Add);` is still refused, and so is
  `function F return P.F;` with `P.F` a type of another package (both checked: "'F' is hidden within its own
  declaration"). Relaxing those too in default
  mode is the consistent Ada 95 rule; `bc3001d` shows what must stay under `-ada83`.
- The fix by extent is narrow: it stops checking selected generic names textually, and relies on resolution to
  refuse the real self-reference. A fix by entity would be more exact: refuse a selected name only when its
  prefix denotes the region the new declaration goes into. That would fix the other rows the same way. It is a
  bigger change.
- tests.zip has 73 ACATS `b83*` tests (RM 8.3 legality). Any change must keep them passing; the suite run above
  covers them.
