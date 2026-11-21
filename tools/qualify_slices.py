"""TurboAda drops a slice's upper bound when the slice is a branch of a conditional expression used as an operand
or actual: (if C then Text (1 .. N) else "") passes all of Text. A qualified slice, Str'(Text (1 .. N)), is
passed right. This qualifies every such branch with Str; tools/check.sh then names any that is not a Str."""
import re, sys
sys.path.insert(0, "tools")
from desugar import tokens

SLICE = re.compile(r"^[A-Za-z_][\w.]*(?:\.all)?\s*\((.*)\)$", re.S)

def toplevel_range(inner):
    depth = 0
    toks = list(tokens(inner))
    for s, e, k in toks:
        p = inner[s:e]
        if k == "other":
            if p == "(":
                depth += 1
            elif p == ")":
                depth -= 1
            elif p == "." and depth == 0 and inner[e:e + 1] == ".":
                return True
            elif p == "," and depth == 0:
                return False
    return False

def balanced_tail(branch):
    m = SLICE.match(branch)
    if not m:
        return False
    open_at = branch.index("(")
    depth = 0
    for s, e, k in tokens(branch[open_at:]):
        p = branch[open_at + s:open_at + e]
        if k == "other" and p == "(":
            depth += 1
        elif k == "other" and p == ")":
            depth -= 1
            if depth == 0 and open_at + e != len(branch):
                return False
    return toplevel_range(m.group(1))

def rewrite(text):
    toks = [(s, e, k) for s, e, k in tokens(text)]
    edits = []
    for i, (s, e, k) in enumerate(toks):
        if not (k == "other" and text[s] == "("):
            continue
        j = i + 1
        while j < len(toks) and toks[j][2] == "other" and text[toks[j][0]].isspace():
            j += 1
        if j >= len(toks) or toks[j][2] != "word" or text[toks[j][0]:toks[j][1]].lower() not in ("if", "case"):
            continue
        if s > 0 and text[s - 1] == "'":
            continue   # already qualified
        is_case = text[toks[j][0]:toks[j][1]].lower() == "case"
        depth = 0
        cuts = []        # (start of branch, end of branch)
        branch_start = None
        for m in range(i, len(toks)):
            ms, me, mk = toks[m]
            p = text[ms:me]
            if mk == "other" and p == "(":
                depth += 1
                continue
            if mk == "other" and p == ")":
                depth -= 1
                if depth == 0:
                    if branch_start is not None:
                        cuts.append((branch_start, ms))
                    break
                continue
            if depth != 1 or mk == "comment":
                continue
            w = p.lower() if mk == "word" else p
            starts = (not is_case and w in ("then", "else")) or (is_case and mk == "other" and p == "=" and text[me:me + 1] == ">")
            ends = (not is_case and w in ("elsif", "else")) or (is_case and mk == "other" and p == "," )
            if ends and branch_start is not None:
                cuts.append((branch_start, ms))
                branch_start = None
            if starts:
                branch_start = me + (1 if is_case else 0)
        for bs, be in cuts:
            raw = text[bs:be]
            branch = raw.strip()
            if branch.startswith(">"):
                continue
            if balanced_tail(branch):
                lead = bs + (len(raw) - len(raw.lstrip()))
                edits.append((lead, lead + len(branch)))
    for a, b in sorted(set(edits), reverse=True):
        text = text[:a] + "Str'(" + text[a:b] + ")" + text[b:]
    return text, len(set(edits))

if __name__ == "__main__":
    total = 0
    for path in sys.argv[1:]:
        text = open(path).read()
        new, count = rewrite(text)
        if count:
            open(path, "w").write(new)
            print(path, count)
            total += count
    print("total", total)
