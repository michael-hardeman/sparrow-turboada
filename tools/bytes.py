#!/usr/bin/env python3
"""One-time pass: Sparrow's bytes move from String/Character to Str/Char, and the string units to Sparrow.Strings.

Usage: bytes.py FILE...   (rewrites each file in place; code only, comments and literals are left alone)
"""
import re
import sys

sys.path.insert(0, __file__.rsplit("/", 1)[0])
from desugar import tokens  # noqa: E402

WORDS = {
    "String": "Str", "Character": "Char", "UTF8_String": "Str_UTF8", "Unbounded_String": "Str_Unbound",
    "To_Unbounded_String": "To_Str_Unbound", "Null_Unbounded_String": "Null_Str_Unbound",
    "Set_Unbounded_String": "Set", "String_Access": "Ptr_Str",
}
UNITS = [
    (r"Ada\.Strings\.Unbounded\.", ""), (r"Ada\.Strings\.Fixed\.", ""), (r"Ada\.Characters\.Handling\.", ""),
    (r"Ada\.Strings\.Hash\b", "Hash"), (r"Ada\.Characters\.Latin_1\.", ""), (r"\bASCII\.", ""),
    (r"Ada\.Strings\.(Both|Left|Right|Forward|Backward)\b", r"\1"),
]
CONTEXT = re.compile(r"^(private )?with (Ada\.Strings(\.\w+)*|Ada\.Characters(\.\w+)*);[^\n]*\n", re.M)
USES = re.compile(r"\buse (Ada\.Strings(\.\w+)*|Ada\.Characters(\.\w+)*);")


def rename(text):
    out = []
    for s, e, k in tokens(text):
        piece = text[s:e]
        if k == "word" and piece in WORDS:
            prev = text[max(0, s - 12):s]
            if not prev.endswith("C.") and not prev.endswith("Standard."):
                piece = WORDS[piece]
        out.append(piece)
    return "".join(out)


def units(text):
    code = []
    for s, e, k in tokens(text):
        code.append((s, e, k))
    result, last = [], 0
    for s, e, k in code:
        if k in ("comment", "string", "char"):
            continue
    # Apply the unit rewrites outside comments and literals, piecewise.
    pieces, pos = [], 0
    for s, e, k in code:
        if k in ("comment", "string", "char"):
            chunk = text[pos:s]
            for a, b in UNITS:
                chunk = re.sub(a, b, chunk)
            pieces.append(chunk)
            pieces.append(text[s:e])
            pos = e
    chunk = text[pos:]
    for a, b in UNITS:
        chunk = re.sub(a, b, chunk)
    pieces.append(chunk)
    return "".join(pieces)


for path in sys.argv[1:]:
    if path.endswith(("sparrow.ads", "sparrow-strings.ads", "sparrow-strings.adb")):
        continue
    with open(path) as f:
        source = f.read()
    had_strings = bool(CONTEXT.search(source))
    text = CONTEXT.sub("", source)
    text = USES.sub("use Strings;", text)
    text = re.sub(r"\buse Strings;\s*use Strings;", "use Strings;", text)
    text = units(rename(text))
    # Every unit sees Sparrow.Strings; the children of Sparrow name it Strings.
    m = re.search(r"^(private |generic|package|procedure|function|separate)", text, re.M)
    if m and "with Sparrow.Strings;" not in text:
        text = text[:m.start()] + "with Sparrow.Strings; use Sparrow.Strings;\n" + \
            ("\n" if not text[:m.start()].strip() else "") + text[m.start():]
    if text != source:
        with open(path, "w") as f:
            f.write(text)
