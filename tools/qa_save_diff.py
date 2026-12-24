# Compare two ranch saves (JSON) and print what differs, key by key.
# usage: python tools/qa_save_diff.py OLD.json NEW.json
import json
import sys


def load(p):
    with open(p, encoding="utf-8", newline="") as f:
        return json.load(f)


def walk(a, b, path, out):
    if isinstance(a, dict) and isinstance(b, dict):
        for k in sorted(set(a) | set(b)):
            if k not in a:
                out.append("%s/%s: only in NEW = %s" % (path, k, json.dumps(b[k])[:90]))
            elif k not in b:
                out.append("%s/%s: only in OLD = %s" % (path, k, json.dumps(a[k])[:90]))
            else:
                walk(a[k], b[k], path + "/" + str(k), out)
    elif isinstance(a, list) and isinstance(b, list):
        if len(a) != len(b):
            out.append("%s: list length %d -> %d" % (path, len(a), len(b)))
        for i in range(min(len(a), len(b))):
            walk(a[i], b[i], "%s[%d]" % (path, i), out)
    elif a != b:
        out.append("%s: %s -> %s" % (path, json.dumps(a)[:60], json.dumps(b)[:60]))


old, new = load(sys.argv[1]), load(sys.argv[2])
diffs = []
walk(old, new, "", diffs)
print("top-level keys: %d old, %d new" % (len(old), len(new)))
print("%d differences" % len(diffs))
for d in diffs[:80]:
    print("  " + d)
