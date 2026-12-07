#!/usr/bin/env python3
"""Where a function's code bytes go, by pseudo-instruction: reads the
output of llc -r88-annotate-pseudos -show-mc-encoding (or of clang with
-mllvm for both) and prints the bytes and count of each pseudo, biggest
first.

    llc -O2 -r88-annotate-pseudos -show-mc-encoding f.ll -o - | pseudo_sizes.py
"""

import re
import sys

ENC = re.compile(r"encoding: \[([^\]]*)\]")


def main():
    sizes, counts, cur = {}, {}, "(none)"
    for line in sys.stdin:
        m = re.match(r"\s*;\s*@(\S+)", line)
        if m:
            cur = m.group(1)
            counts[cur] = counts.get(cur, 0) + 1
            continue
        e = ENC.search(line)
        if e and not line.lstrip().startswith(";"):
            n = len([b for b in e.group(1).split(",") if b.strip()])
            sizes[cur] = sizes.get(cur, 0) + n
    total = sum(sizes.values())
    for name, n in sorted(sizes.items(), key=lambda kv: -kv[1])[:int(sys.argv[1]) if len(sys.argv) > 1 else 25]:
        c = counts.get(name, 0)
        print("%7d %5.1f%%  %5d x %6.1f  %s" % (n, 100.0 * n / total, c, n / max(c, 1), name))
    print("%7d total" % total)


if __name__ == "__main__":
    main()
