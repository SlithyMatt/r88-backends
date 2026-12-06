#!/usr/bin/env python3
"""Turn libmisterocket's GNU as sources back into an r88asm SDK.

    python3 sdk-glue/tools/gas2r88.py [--lib DIR] --out DIR

This checks the conversion: there is no r88 GNU assembler yet, so instead
the converted sources are read the way GNU as reads them (its operator
precedence, macro arguments separated by commas or spaces, .fill's
repeat/size/value, .ascii's escapes) and written out again for r88asm. If
the programs built with the result are byte-for-byte the same as with the
original SDK, the conversion kept their meaning, as far as these rules
model GNU as.

It also turns single files back, for code written in GNU as syntax by hand
(the C wrappers): gas2r88.py --file x.s prints the r88asm version.
"""

import argparse
import json
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import r88expr as X  # noqa: E402
from convert_sdk import split_comment, GLUE, LIB  # noqa: E402

REGISTERS = {"a", "b", "c", "bc", "dd", "ee", "sp", "(bc)", "(dd)", "(sp)"}

LABEL_RE = re.compile(r"^(\s*)((?:\.L)?[A-Za-z_][A-Za-z0-9_]*(?:\\@)?):")
CONST_RE = re.compile(r"^(\s*)([A-Za-z_][A-Za-z0-9_]*)(\s*)=(?!=)(\s*)(.*?)(\s*)$")
WORD_RE = re.compile(r"^(\s*)(\.[A-Za-z0-9_]+|[A-Za-z_][A-Za-z0-9_]*)(\s*)(.*?)(\s*)$")


class BackError(Exception):
    pass


def gas_split_macro_args(text):
    """Macro arguments as GNU as separates them: at commas, and at spaces
    and tabs, outside quotes and parentheses."""
    out, cur, depth, i = [], "", 0, 0
    while i < len(text):
        ch = text[i]
        if ch == '"':
            j = text.index('"', i + 1)
            cur += text[i:j + 1]
            i = j + 1
            continue
        if ch == "(":
            depth += 1
        elif ch == ")":
            depth -= 1
        if depth == 0 and ch in " \t,":
            if cur:
                out.append(cur)
            cur = ""
        else:
            cur += ch
        i += 1
    if cur:
        out.append(cur)
    return out


def split_commas(text):
    out, cur, depth, i = [], "", 0, 0
    while i < len(text):
        ch = text[i]
        if ch == '"':
            j = text.index('"', i + 1)
            cur += text[i:j + 1]
            i = j + 1
            continue
        if ch == "(":
            depth += 1
        elif ch == ")":
            depth -= 1
        if ch == "," and depth == 0:
            out.append(cur.strip())
            cur = ""
        else:
            cur += ch
        i += 1
    if cur.strip():
        out.append(cur.strip())
    return out


def back_expr(text, where):
    try:
        return X.emit_r88(X.parse(text.strip(), X.GAS))
    except X.ExprError as e:
        raise BackError("%s: %s" % (where, e))


def back_string(s):
    body = s.strip()[1:-1].replace("\\000", "\\0")
    return '"' + body + '"'


def back_line(text, macros, where):
    code, comment = split_comment(text)
    label = ""
    m = LABEL_RE.match(code)
    if m:
        lab = m.group(2)
        lm = re.match(r"\.L(\w+)\\@$", lab)
        label = m.group(1) + ("@" + lm.group(1) if lm else lab) + ":"
        code = code[m.end():]
    out_code = code
    c = CONST_RE.match(code) if not label else None
    if c:
        out_code = c.group(1) + c.group(2) + c.group(3) + "=" + c.group(4) + back_expr(c.group(5), where)
    else:
        w = WORD_RE.match(code)
        if w and w.group(2):
            ind, word, sep, rest = w.group(1), w.group(2), w.group(3) or " ", w.group(4)
            d = word.lower()
            if d == ".ascii":
                out_code = ind + ".byte" + sep + back_string(rest)
            elif d == ".byte":
                out_code = ind + ".byte" + sep + ", ".join(back_expr(a, where) for a in split_commas(rest))
            elif d == ".2byte":
                out_code = ind + ".word" + sep + ", ".join(back_expr(a, where) for a in split_commas(rest))
            elif d == ".skip":
                out_code = ind + ".res" + sep + back_expr(rest, where)
            elif d == ".fill":
                a = split_commas(rest)
                if len(a) != 3 or back_expr(a[1], where) != "1":
                    raise BackError("%s: .fill needs repeat, 1, value" % where)
                out_code = ind + ".fill" + sep + back_expr(a[0], where) + ", " + back_expr(a[2], where)
            elif d == ".if":
                out_code = ind + word + sep + back_expr(rest, where)
            elif d in (".ifdef", ".ifndef", ".else", ".endif", ".error", ".include"):
                pass
            elif d == ".macro":
                out_code = ind + ".macro" + sep + rest
            elif d == ".endm":
                out_code = ind + ".endmacro"
            elif d.startswith("."):
                raise BackError("%s: unexpected %s" % (where, word))
            elif word in macros:
                args = [back_expr(a, where) for a in gas_split_macro_args(rest)]
                if len(args) != macros[word]:
                    raise BackError("%s: GNU as would pass %d arguments to %s, which takes %d: %r"
                                    % (where, len(args), word, macros[word], rest))
                out_code = ind + word + (sep + ", ".join(args) if args else "")
            else:
                op = rest.strip()
                if not op:
                    out_code = ind + word
                elif op.lower() in REGISTERS:
                    out_code = ind + word + sep + op
                elif op.startswith("#"):
                    out_code = ind + word + sep + "#" + back_expr(op[1:], where)
                else:
                    out_code = ind + word + sep + back_expr(op, where)
    line = label + out_code
    if comment:
        line = line.rstrip()
        orig_code = text[:len(text) - len(comment)]
        if len(line) <= len(orig_code.rstrip()):
            line = line.ljust(len(orig_code.rstrip())) + orig_code[len(orig_code.rstrip()):] + comment
        else:
            line = line + " " + comment
    return line.rstrip()


def macro_arity(texts):
    """name -> number of parameters, for every .macro in some files."""
    out = {}
    for text in texts:
        for line in text.splitlines():
            code, _ = split_comment(line)
            m = re.match(r"\s*\.macro\s+(\w+)\s*(.*)$", code)
            if m:
                params = [p for p in re.split(r"[\s,]+", m.group(2).strip()) if p]
                out[m.group(1)] = len(params)
    return out


HEADER_LINE = re.compile(r'; Generated from|; sdk-glue/tools/|; r88asm: |\s*$|'
                         r'\t\.include "sdk_all\.inc"|\t\.(section|globl|type)\b')


def body_lines(text):
    """The lines of a generated .s file after its header."""
    lines = text.splitlines()
    i = 0
    while i < len(lines) and HEADER_LINE.match(lines[i]):
        i += 1
    out = []
    for line in lines[i:]:
        if re.match(r'\s*\.(section|globl|type)\b|\s*\.include\s+"sdk_all\.inc"', line):
            continue
        out.append(line)
    return out


def back_file(text, macros, name):
    return "\n".join(back_line(l, macros, "%s:%d" % (name, n + 1))
                     for n, l in enumerate(body_lines(text))) + "\n"


def rebuild(lib, out):
    with open(os.path.join(lib, "manifest.json")) as f:
        manifest = json.load(f)
    read = lambda n: open(os.path.join(lib, n)).read()  # noqa: E731
    incs = [e["inc"] for e in manifest["files"]]
    macros = macro_arity(read(i) for i in incs)
    os.makedirs(out, exist_ok=True)
    includes = []
    for e in manifest["files"]:
        src = e["source"]
        text = back_file(read(e["inc"]), macros, e["inc"])
        for it in e["items"]:
            body = back_file(read(it["file"]), macros, it["file"])
            if it["kind"] == "block":
                text += ".ifused %s\n%s.endif\n" % (", ".join(it["names"]), body)
            elif it["kind"] == "entry":
                text += ".org $0000\n" + body
            else:
                text += body
        with open(os.path.join(out, src), "w") as f:
            f.write(text)
        if src not in ("misterocket.inc", "sdk.inc"):
            includes.append(src)
    with open(os.path.join(out, "sdk.asm"), "w") as f:
        f.write("".join('.include "%s"\n' % s for s in includes))


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--lib", default=os.path.join(GLUE, LIB))
    ap.add_argument("--out")
    ap.add_argument("--file", help="turn one GNU as file back, to standard output")
    args = ap.parse_args()
    try:
        if args.file:
            lib_incs = [os.path.join(args.lib, f) for f in os.listdir(args.lib) if f.endswith(".inc")]
            macros = macro_arity(open(p).read() for p in lib_incs)
            sys.stdout.write(back_file(open(args.file).read(), macros, os.path.basename(args.file)))
        else:
            if not args.out:
                ap.error("--out is needed")
            rebuild(args.lib, args.out)
    except BackError as e:
        sys.exit("gas2r88: %s" % e)


if __name__ == "__main__":
    main()
