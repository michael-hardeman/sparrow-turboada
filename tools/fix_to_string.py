"""Where the compiler says To_String's actual is not a Str, the call meant Unbounded's To_String: use To_Str."""
import re, subprocess, sys
for path in sys.argv[1:]:
    for _ in range(6):
        out = subprocess.run(["tools/check.sh", path], capture_output=True, text=True).stdout
        hits = set()
        for m in re.finditer(r"^(\S+?):(\d+):(\d+): error: actual parameter is not of the type of formal 'Item'", out, re.M):
            hits.add((m.group(1), int(m.group(2)), int(m.group(3))))
        changed = False
        for file, line, col in sorted(hits, reverse=True):
            lines = open(file).read().split("\n")
            text = lines[line - 1]
            start = text.rfind("To_String (", 0, col - 1)
            if start >= 0 and not text[:start].rstrip().endswith(" with"):
                lines[line - 1] = text[:start] + "To_Str (" + text[start + len("To_String ("):]
                open(file, "w").write("\n".join(lines))
                changed = True
        if not changed:
            break
