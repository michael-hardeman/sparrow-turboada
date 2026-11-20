#!/usr/bin/env python3
"""One-time mechanical pass over the GNAT sources: SPARK aspects and pragmas out, Ada 2022 brackets to parentheses.

Usage: desugar.py FILE...   (rewrites each file in place)
"""
import re
import sys

DROPPED_ASPECTS = {
    "spark_mode", "global", "depends", "always_terminates", "exceptional_cases", "ghost", "subprogram_variant",
    "abstract_state", "initializes", "initial_condition", "refined_state", "refined_global", "refined_depends",
    "refined_post", "relaxed_initialization", "async_readers", "async_writers", "effective_reads",
    "effective_writes", "contract_cases", "pure", "preelaborate", "elaborate_body", "annotate", "no_return",
    "unreferenced", "inline", "type_invariant", "nonblocking", "side_effects", "pre", "post",
    "dynamic_predicate", "static_predicate", "predicate", "pre'class", "post'class",
}
DROPPED_PRAGMAS = {"loop_invariant", "loop_variant", "spark_mode", "annotate", "unreferenced", "warnings",
                   "unreferenced_objects", "assume", "assert_and_cut", "assert", "debug", "preelaborate", "pure", "elaborate_body"}


def tokens(text):
    """Yield (start, end, kind) over text; kinds: comment, string, char, word, other."""
    i, n = 0, len(text)
    while i < n:
        c = text[i]
        if text.startswith("--", i):
            j = text.find("\n", i)
            j = n if j < 0 else j
            yield i, j, "comment"
            i = j
        elif c == '"':
            j = i + 1
            while j < n:
                if text[j] == '"':
                    if j + 1 < n and text[j + 1] == '"':
                        j += 2
                        continue
                    break
                j += 1
            yield i, j + 1, "string"
            i = j + 1
        elif c == "'" and i + 2 < n and text[i + 2] == "'" and not (i > 0 and (text[i - 1].isalnum() or text[i - 1] in "_)")):
            yield i, i + 3, "char"
            i += 3
        elif c.isalpha():
            j = i
            while j < n and (text[j].isalnum() or text[j] == "_"):
                j += 1
            yield i, j, "word"
            i = j
        else:
            yield i, i + 1, "other"
            i += 1


def brackets(text):
    out = []
    for s, e, k in tokens(text):
        piece = text[s:e]
        if k == "other" and piece == "[":
            piece = "("
        elif k == "other" and piece == "]":
            piece = ")"
        out.append(piece)
    return "".join(out)


def strip_aspects(text):
    toks = [(s, e, k, text[s:e]) for s, e, k in tokens(text) if k != "comment" and not text[s:e].isspace()]
    removals = []   # (start, end) spans to delete
    for idx, (s, e, k, w) in enumerate(toks):
        if not (k == "word" and w.lower() == "with"):
            continue
        # Aspect specification: "with Name" followed by "=>", ",", ";" or "is" at the top level.
        if idx + 1 >= len(toks) or toks[idx + 1][2] != "word":
            continue
        prev = toks[idx - 1][3].lower() if idx else ";"
        if prev in (";", "private") or toks[idx + 1][3].lower() in ("function", "procedure", "package", "record",
                                                                     "private", "null"):
            continue
        nxt = toks[idx + 2][3] if idx + 2 < len(toks) else ";"
        if nxt not in ("=>", ",", ";", "is", "=", "'") and toks[idx + 2][3].lower() != "is":
            # "=>" is tokenized as "=" then ">"
            continue
        # Collect the aspect items until ";" or "is" at depth 0.
        items, depth, j, start = [], 0, idx + 1, idx + 1
        while j < len(toks):
            t = toks[j][3]
            if t == "(":
                depth += 1
            elif t == ")":
                depth -= 1
            elif depth == 0 and (t == ";" or t.lower() in ("is", "renames")) and toks[j][2] in ("other", "word"):
                break
            elif depth == 0 and t == ",":
                items.append((start, j))
                start = j + 1
            j += 1
        items.append((start, j))
        names = [toks[a][3].lower() for a, b in items]
        if not any(name in DROPPED_ASPECTS for name in names):
            continue
        kept = [(a, b) for (a, b), name in zip(items, names) if name not in DROPPED_ASPECTS]
        end_tok = toks[j]
        if not kept:
            removals.append((toks[idx - 1][1], end_tok[0], ""))
        else:
            pieces = ", ".join(text[toks[a][0]:toks[b - 1][1]] for a, b in kept)
            removals.append((s, end_tok[0], "with " + pieces + (" " if end_tok[3].lower() != ";" else "")))
    for a, b, new in sorted(removals, reverse=True):
        if text[b:b + 2].lower() == "is" or text[b:b + 7].lower() == "renames":
            new = new if new.endswith(" ") else new + " " if new else " "
            # Keep "is" on its own line if the original had a newline before it.
            gap = text[a:b]
            if "\n" in gap and not new.strip():
                tail = gap[gap.rfind("\n"):]
                new = tail
        text = text[:a] + new + text[b:]
    return text


def strip_pragmas(text):
    lines = text.split("\n")
    out, skipping = [], False
    i = 0
    while i < len(lines):
        line = lines[i]
        m = re.match(r"\s*pragma\s+([A-Za-z_]+)", line)
        if m and m.group(1).lower() in DROPPED_PRAGMAS:
            depth = 0
            while True:
                code = re.sub(r'"[^"]*"', '""', lines[i].split("--")[0])
                depth += code.count("(") - code.count(")")
                if depth <= 0 and code.rstrip().endswith(";"):
                    break
                i += 1
            i += 1
            continue
        out.append(line)
        i += 1
    return "\n".join(out)


for path in sys.argv[1:]:
    with open(path) as f:
        source = f.read()
    result = strip_pragmas(strip_aspects(brackets(source)))
    if result != source:
        with open(path, "w") as f:
            f.write(result)
