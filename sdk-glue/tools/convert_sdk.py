#!/usr/bin/env python3
"""Convert the MiSTeRocket SDK from r88asm syntax to GNU assembler syntax.

    python3 sdk-glue/tools/convert_sdk.py [--sdk DIR] [--out DIR] [--check]

Reads the SDK (by default ../misterocket/sdk beside this repository) and
writes libmisterocket's sources to sdk-glue/libmisterocket:

  misterocket.inc, sdk.inc, start.inc, ...   definitions: constants, settings,
                                             workspace addresses and macros
  sdk_all.inc                                all of them, in the SDK's order
  entry.s                                    the jump to _sdk_start at $0000
  start.s                                    code outside any .ifused block
  <file>_<routine>.s                         one file for each .ifused block
  workspace.s                                the workspace variables, global
  manifest.json                              how the files map to the SDK

and the C headers generated from it to sdk-glue/include/misterocket:

  io.h                                       misterocket.inc's definitions
  sdk_defs.h                                 the SDK's constants, settings and
                                             workspace variables

Each .ifused block becomes its own object file in libmisterocket.a, so the
linker takes a routine only when something uses it, as .ifused does, and a
program's own definition of a name keeps the library's from being taken.

--check writes nothing, and fails if the files differ from what would be
written (for CI, after the SDK changes).

The conversion:
  sym.low, sym.high           lo(sym), hi(sym)
  $FF, %1010, 'A'             0xFF, 0b1010, 65
  expressions                 parenthesized, since GNU as groups operators
                              differently
  ~x                          (~x & 0xFFFF): r88asm inverts 16 bits
  .byte "text", 0             .ascii "text" then .byte 0
  .word, .addr, .dw           .2byte
  .db                         .byte
  .res n, .ds n               .skip n
  .fill n, v                  .fill n, 1, v
  .macro p ... p ... @l       .macro p ... \\p ... .Ll\\@ ... .endm
  .org $FF00 + .res           absolute symbols (the workspace)
  .ifused a, b ... .endif     a section and a file of its own; a and b global
"""

import argparse
import json
import os
import re
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import r88expr as X  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
DEFAULT_SDK = os.path.join(os.path.dirname(REPO), "misterocket", "sdk")
GLUE = os.path.dirname(HERE)
DEFAULT_OUT = GLUE
LIB = "libmisterocket"
INCLUDE = os.path.join("include", "misterocket")

REGISTERS = {"a", "b", "c", "bc", "dd", "ee", "sp", "(bc)", "(dd)", "(sp)"}

# Symbols a program provides
EXTERNAL = {"main"}


class ConvertError(Exception):
    pass


# ---------------------------------------------------------------------------
# Reading r88asm lines
# ---------------------------------------------------------------------------
def split_comment(line):
    """(code, comment): the comment starts at the first ; outside a string or
    character constant."""
    i, n = 0, len(line)
    while i < n:
        ch = line[i]
        if ch == '"':
            i += 1
            while i < n and line[i] != '"':
                i += 2 if line[i] == "\\" else 1
        elif ch == "'":
            m = re.match(r"'(\\.|[^\\'])'", line[i:])
            if m:
                i += m.end() - 1
        elif ch == ";":
            return line[:i], line[i:]
        i += 1
    return line, ""


def split_args(text):
    """Split at commas outside parentheses, strings and characters."""
    out, depth, cur, i = [], 0, "", 0
    while i < len(text):
        ch = text[i]
        if ch == '"':
            j = i + 1
            while j < len(text) and text[j] != '"':
                j += 2 if text[j] == "\\" else 1
            cur += text[i:j + 1]
            i = j + 1
            continue
        if ch == "'":
            m = re.match(r"'(\\.|[^\\'])'", text[i:])
            if m:
                cur += m.group(0)
                i += m.end()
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
    if cur.strip() or out:
        out.append(cur.strip())
    return out


LABEL_RE = re.compile(r"^(\s*)(@?[A-Za-z_][A-Za-z0-9_]*):")
CONST_RE = re.compile(r"^(\s*)([A-Za-z_][A-Za-z0-9_]*)(\s*)=(?!=)(\s*)(.*?)(\s*)$")
WORD_RE = re.compile(r"^(\s*)(\.?[A-Za-z_][A-Za-z0-9_]*)(\s*)(.*?)(\s*)$")


class Line:
    """One source line, taken apart."""

    def __init__(self, text, where):
        self.text = text
        self.where = where
        code, self.comment = split_comment(text)
        self.label = None
        self.label_text = ""
        m = LABEL_RE.match(code)
        if m:
            self.label = m.group(2)
            self.label_text = code[:m.end()]
            code = code[m.end():]
        self.code = code
        self.kind = None          # None, 'const', 'directive', 'stmt'
        self.word = None
        self.rest = ""
        c = CONST_RE.match(code)
        if c and not self.label:
            self.kind = "const"
            self.word = c.group(2)
            self.rest = c.group(5)
            return
        w = WORD_RE.match(code)
        if w and w.group(2):
            self.word = w.group(2)
            self.rest = w.group(4)
            self.kind = "directive" if self.word.startswith(".") else "stmt"
        elif code.strip():
            raise ConvertError("%s: can't read %r" % (where, text))

    @property
    def directive(self):
        return self.word.lower() if self.kind == "directive" else None

    def is_blank(self):
        return self.kind is None and self.label is None


def read_lines(path):
    with open(path) as f:
        return [Line(t.rstrip("\n"), "%s:%d" % (os.path.basename(path), i + 1))
                for i, t in enumerate(f)]


# ---------------------------------------------------------------------------
# Converting one line
# ---------------------------------------------------------------------------
class Context:
    def __init__(self, macros, params=()):
        self.macros = macros          # name -> parameter names
        self.params = tuple(params)
        self.refs = set()             # symbols used
        self.invoked = set()          # macros used


def conv_expr(text, ctx, where, compact=None, truth_ok=False):
    """Convert an expression; written without spaces if the original had
    none, unless `compact` says otherwise."""
    if compact is None:
        compact = not re.search(r"\s", text.strip())
    try:
        tree = X.parse(text, X.R88ASM)
    except X.ExprError as e:
        raise ConvertError("%s: %s" % (where, e))
    if not truth_ok and X.uses_truth_value(tree):
        raise ConvertError("%s: a comparison's value is used as a number in %r "
                           "(r88asm gives 1 for true, GNU as -1)" % (where, text))
    for name in X.idents(tree):
        if name not in ctx.params and not name.startswith("@"):
            ctx.refs.add(name)
    return X.emit_gas(tree, ctx.params, compact=compact)


def conv_operand(text, ctx, where):
    t = text.strip()
    if not t:
        return ""
    if t.lower() in REGISTERS:
        return t
    if t.startswith("#"):
        return "#" + conv_expr(t[1:], ctx, where)
    return conv_expr(t, ctx, where)


def conv_string(s):
    """An r88asm string literal (with its quotes) as a GNU as one."""
    body = s[1:-1]
    out, i = "", 0
    while i < len(body):
        if body[i] == "\\":
            e = body[i + 1]
            out += {"0": "\\000", "'": "'"}.get(e, "\\" + e)
            i += 2
        else:
            out += body[i]
            i += 1
    return '"' + out + '"'


def conv_label(label):
    if label.startswith("@"):
        return ".L" + label[1:] + "\\@"
    return label


def join(prefix_ws, label_text, body, comment, orig):
    """Put a converted line together, keeping the comment where it was when
    the code still fits before it."""
    head = label_text + body
    if not comment:
        return head.rstrip()
    orig_code = orig[:len(orig) - len(comment)]
    gap = orig_code[len(orig_code.rstrip()):]
    if not head.strip():
        return orig_code + comment
    if len(head.rstrip()) <= len(orig_code.rstrip()):
        return head.rstrip().ljust(len(orig_code.rstrip())) + gap + comment
    return head.rstrip() + (gap if gap else " ") + comment


def convert_line(line, ctx):
    """Convert one line (not a structural directive). Returns a list of lines."""
    where = line.where
    label_text = ""
    if line.label:
        label_text = line.label_text.replace(line.label + ":", conv_label(line.label) + ":")
    ind = re.match(r"\s*", line.code).group(0)
    if line.kind is None:
        return [join("", label_text, line.code, line.comment, line.text)]
    if line.kind == "const":
        c = CONST_RE.match(line.code)
        body = c.group(1) + c.group(2) + c.group(3) + "=" + c.group(4) + conv_expr(c.group(5), ctx, where)
        return [join("", "", body, line.comment, line.text)]
    word, rest = line.word, line.rest
    sep = re.match(r"\s*\S+(\s*)", line.code).group(1)
    d = line.directive
    if d in (".byte", ".db"):
        groups = []
        for a in split_args(rest):
            kind = "str" if a.startswith('"') else "byte"
            val = conv_string(a) if kind == "str" else conv_expr(a, ctx, where)
            if groups and groups[-1][0] == kind and kind == "byte":
                groups[-1][1].append(val)
            else:
                groups.append((kind, [val]))
        out = []
        for i, (kind, vals) in enumerate(groups):
            body = ind + (".ascii" if kind == "str" else ".byte") + sep + ", ".join(vals)
            if i == 0:
                out.append(join("", label_text, body, line.comment, line.text))
            else:
                out.append(ind + body.lstrip() if not ind else body)
        return out
    if d in (".word", ".addr", ".dw"):
        vals = [conv_expr(a, ctx, where) for a in split_args(rest)]
        return [join("", label_text, ind + ".2byte" + sep + ", ".join(vals), line.comment, line.text)]
    if d in (".res", ".ds"):
        return [join("", label_text, ind + ".skip" + sep + conv_expr(rest, ctx, where), line.comment, line.text)]
    if d == ".fill":
        a = split_args(rest)
        count = conv_expr(a[0], ctx, where)
        value = conv_expr(a[1], ctx, where) if len(a) > 1 else "0"
        return [join("", label_text, ind + ".fill" + sep + count + ", 1, " + value, line.comment, line.text)]
    if d in (".if",):
        return [join("", label_text, ind + word + sep + conv_expr(rest, ctx, where, truth_ok=True),
                     line.comment, line.text)]
    if d in (".ifdef", ".ifndef"):
        name = rest.strip()
        if name in ctx.params:
            raise ConvertError("%s: %s of a macro parameter" % (where, d))
        return [join("", label_text, line.code, line.comment, line.text)]
    if d in (".else", ".endif", ".error", ".include"):
        return [join("", label_text, line.code, line.comment, line.text)]
    if d is not None:
        raise ConvertError("%s: %s is not handled here" % (where, word))
    # An instruction or a macro
    if word in ctx.macros:
        ctx.invoked.add(word)
        args = split_args(rest)
        for a in args:
            if a.lower() in REGISTERS or a.startswith("#"):
                raise ConvertError("%s: register or immediate macro argument %r" % (where, a))
        # GNU as also separates macro arguments with spaces, so write them
        # without any
        conv = [conv_expr(a, ctx, where, compact=True) for a in args]
        return [join("", label_text, ind + word + (sep if conv else "") + ", ".join(conv), line.comment, line.text)]
    return [join("", label_text, ind + word + (sep + conv_operand(rest, ctx, where) if rest.strip() else ""),
                 line.comment, line.text)]


# ---------------------------------------------------------------------------
# Taking a source file apart
# ---------------------------------------------------------------------------
class Item:
    """A piece of a source file that becomes one output file, or part of one."""

    def __init__(self, kind, names=(), org=None):
        self.kind = kind          # 'decl', 'block', 'code', 'entry'
        self.names = list(names)  # for a block: the .ifused names
        self.org = org
        self.lines = []           # Line objects
        self.out = []             # converted text lines
        self.labels = []          # labels defined (not @ local)
        self.refs = set()
        self.invoked = set()
        self.file = None


def parse_source(path, macros):
    """Split a source file into its declarations (one 'decl' item) and its
    code ('block', 'code' and 'entry' items, in order). Macro definitions
    are collected into `macros`."""
    lines = read_lines(path)
    decl = Item("decl")
    items = []
    pending = []                  # comments and blank lines not yet placed
    i = 0
    mode = None                   # None, 'ws' (the workspace), 'entry'
    ws_loc = None
    code_started = False

    def place_pending(target):
        target.lines.extend(pending)
        del pending[:]

    while i < len(lines):
        ln = lines[i]
        d = ln.directive
        if ln.is_blank() or (ln.kind is None and ln.label is None):
            pending.append(ln)
            i += 1
            continue
        if d == ".macro":
            parts = ln.rest.split(None, 1)
            name = parts[0].rstrip(",")
            params = [p.strip() for p in parts[1].split(",")] if len(parts) > 1 else []
            body = []
            j = i + 1
            while lines[j].directive not in (".endmacro", ".endm"):
                body.append(lines[j])
                j += 1
            macros[name] = {"params": params, "header": ln, "body": body, "end": lines[j]}
            if code_started:
                raise ConvertError("%s: macro after code" % ln.where)
            place_pending(decl)
            decl.lines.append(("macro", name))
            i = j + 1
            continue
        if d == ".org":
            org = ln.rest.strip()
            place_pending(decl if not code_started else items[-1])
            if X.evaluate(X.parse(org, X.R88ASM), {}) == 0xFF00:
                mode, ws_loc = "ws", 0xFF00
            elif X.evaluate(X.parse(org, X.R88ASM), {}) == 0x0000:
                mode = "entry"
                items.append(Item("entry", org=0))
                code_started = True
            else:
                raise ConvertError("%s: unexpected .org %s" % (ln.where, org))
            i += 1
            continue
        if d == ".ifused":
            names = [n.strip() for n in ln.rest.split(",")]
            blk = Item("block", names)
            place_pending(blk)
            depth = 0
            j = i + 1
            while True:
                dj = lines[j].directive
                if dj in (".if", ".ifdef", ".ifndef", ".ifused"):
                    depth += 1
                elif dj == ".endif":
                    if depth == 0:
                        break
                    depth -= 1
                blk.lines.append(lines[j])
                j += 1
            items.append(blk)
            code_started = True
            i = j + 1
            continue
        if mode == "ws":
            # The workspace: labels at fixed addresses
            if ln.label and (ln.kind is None or d in (".res", ".ds")):
                place_pending(decl)
                decl.lines.append(("equ", ln.label, ws_loc, ln))
                if d in (".res", ".ds"):
                    ws_loc += X.evaluate(X.parse(ln.rest, X.R88ASM), {})
                i += 1
                continue
            if d in (".res", ".ds"):
                raise ConvertError("%s: .res without a label in the workspace" % ln.where)
        if mode == "entry" or (code_started and mode != "ws"):
            target = items[-1] if items and items[-1].kind in ("code", "entry") else None
            if target is None:
                target = Item("code")
                items.append(target)
            place_pending(target)
            target.lines.append(ln)
            i += 1
            continue
        is_decl = ln.kind == "const" or d in (".if", ".ifdef", ".ifndef", ".else", ".endif", ".error", ".include")
        if is_decl and ln.label is None:
            place_pending(decl)
            decl.lines.append(ln)
            i += 1
            continue
        # The first code outside a block
        code_started = True
        it = Item("code")
        place_pending(it)
        it.lines.append(ln)
        items.append(it)
        i += 1
    if pending:
        (items[-1] if items else decl).lines.extend(pending)
    return decl, items


def convert_lines(lines, ctx, labels=None):
    """Convert lines; `labels` collects the labels defined."""
    out = []
    for ln in lines:
        if ln.label and not ln.label.startswith("@") and labels is not None:
            labels.append(ln.label)
        out.extend(convert_line(ln, ctx))
    return out


def convert_macro(name, m, macros):
    ctx = Context(macros, m["params"])
    h = m["header"]
    out = [join("", "", re.sub(r"\.macro", ".macro", h.code, flags=re.I), h.comment, h.text)]
    body = convert_lines(m["body"], ctx)
    out.extend(body)
    e = m["end"]
    end_code = re.sub(r"\.endmacro|\.endm\b", ".endm", e.code, flags=re.I)
    out.append(join("", "", end_code, e.comment, e.text))
    m["refs"] = ctx.refs
    m["invoked"] = ctx.invoked
    return out


# ---------------------------------------------------------------------------
# The whole SDK
# ---------------------------------------------------------------------------
HEADER = """; Generated from the MiSTeRocket SDK ({src}) by
; sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
"""


def sdk_sources(sdk):
    """The SDK's source files, in the order sdk.inc and sdk.asm include them."""
    order = ["misterocket.inc", "sdk.inc"]
    for ln in read_lines(os.path.join(sdk, "sdk.asm")):
        if ln.directive == ".include":
            order.append(ln.rest.strip().strip('"'))
    return order


def sdk_version(sdk):
    try:
        root = subprocess.run(["git", "-C", sdk, "rev-parse", "--show-toplevel"],
                              capture_output=True, text=True, check=True).stdout.strip()
        # The last commit that changed the SDK, so that commits elsewhere in
        # misterocket don't make the generated files out of date
        rev = subprocess.run(["git", "-C", sdk, "log", "-1", "--format=%h", "--", ".",
                              ":!*.md"],
                             capture_output=True, text=True, check=True).stdout.strip()
        dirty = subprocess.run(["git", "-C", sdk, "status", "--porcelain", "--", ".",
                                ":!*.md"],
                               capture_output=True, text=True, check=True).stdout.strip()
        return "misterocket %s%s, %s" % (rev, "+changes" if dirty else "",
                                         os.path.relpath(sdk, root))
    except (subprocess.CalledProcessError, FileNotFoundError):
        return "misterocket sdk"


def symbol_type(item, label):
    """@function if the label is followed by code, else @object."""
    seen = False
    for ln in item.lines:
        if ln.label == label:
            seen = True
        if seen and ln.kind in ("stmt", "directive"):
            if ln.kind == "stmt" or ln.directive in (".if", ".ifdef", ".ifndef"):
                return "@function"
            return "@object"
    return "@function"


def convert(sdk):
    """Convert the SDK. Returns {filename: text} and the manifest."""
    macros = {}
    version = sdk_version(sdk)
    sources = sdk_sources(sdk)
    parsed = []
    for src in sources:
        decl, items = parse_source(os.path.join(sdk, src), macros)
        parsed.append((src, decl, items))

    files = {}
    equates = set()           # names the .inc files define
    manifest = {"source": version, "files": []}
    header = HEADER.format(src=version)

    # Definitions
    for src, decl, items in parsed:
        base = os.path.splitext(src)[0]
        inc = "misterocket.inc" if src == "misterocket.inc" else base + ".inc"
        ctx = Context(macros)
        out = []
        for entry in decl.lines:
            if isinstance(entry, tuple) and entry[0] == "macro":
                out.extend(convert_macro(entry[1], macros[entry[1]], macros))
            elif isinstance(entry, tuple) and entry[0] == "equ":
                _, name, addr, ln = entry
                equates.add(name)
                ind = re.match(r"\s*", ln.text).group(0)
                body = "%s%s = 0x%04X" % (ind, name, addr)
                width = len(ln.code.rstrip())
                out.append(body.ljust(width) + ((" " if len(body) >= width else "") + ln.comment
                                                if ln.comment else "") if ln.comment else body)
            else:
                if entry.kind == "const":
                    equates.add(entry.word)
                out.extend(convert_line(entry, ctx))
        if src == "misterocket.inc":
            out = [l.replace("for r88asm", "for GNU as (r88-elf-as)") for l in out]
        files[inc] = header + "\n".join(out).rstrip() + "\n"
        src_entry = {"source": src, "inc": inc, "items": []}
        manifest["files"].append(src_entry)

    # Code
    member_labels = {}
    for (src, decl, items), src_entry in zip(parsed, manifest["files"]):
        base = os.path.splitext(src)[0]
        n_code = 0
        for it in items:
            ctx = Context(macros)
            it.out = convert_lines(it.lines, ctx, it.labels)
            it.refs = ctx.refs
            it.invoked = ctx.invoked
            if it.kind == "block":
                it.file = it.names[0].lstrip("_") + ".s"
            elif it.kind == "entry":
                it.file = "entry.s"
            else:
                n_code += 1
                it.file = base + (".s" if n_code == 1 else "_%d.s" % n_code)
            if it.file in files or it.file in member_labels:
                raise ConvertError("two outputs named %s" % it.file)
            for lab in it.labels:
                for other, labs in member_labels.items():
                    if lab in labs:
                        raise ConvertError("%s is defined in %s and %s" % (lab, other, it.file))
            member_labels[it.file] = set(it.labels)
            src_entry["items"].append({"file": it.file, "kind": it.kind, "names": it.names})

    # Symbols a macro uses, through the macros it uses
    def macro_refs(name, seen=None):
        seen = seen or set()
        if name in seen:
            return set()
        seen.add(name)
        m = macros[name]
        refs = set(m["refs"])
        for sub in m["invoked"]:
            refs |= macro_refs(sub, seen)
        return refs

    all_items = [it for _, _, items in parsed for it in items]
    for it in all_items:
        for mname in it.invoked:
            it.refs |= macro_refs(mname)
        it.refs -= set(macros)

    defined_in = {}
    for it in all_items:
        for lab in it.labels:
            defined_in[lab] = it

    # Check that every symbol is defined somewhere, and make the ones used
    # from another file global
    problems = []
    for it in all_items:
        for ref in sorted(it.refs):
            if ref in it.labels or ref in equates or ref in EXTERNAL:
                continue
            if ref not in defined_in:
                problems.append("%s uses %s, which nothing defines" % (it.file, ref))
    for m in macros.values():
        for ref in m["refs"]:
            if ref not in equates and ref not in defined_in and ref not in EXTERNAL and ref not in macros:
                problems.append("a macro uses %s, which nothing defines" % ref)
    if problems:
        raise ConvertError("\n".join(problems))

    exported = {it.file: set() for it in all_items}
    for it in all_items:
        exported[it.file] |= set(it.names)
        for ref in it.refs:
            owner = defined_in.get(ref)
            if owner is not None and owner is not it:
                exported[owner.file].add(ref)
    # What the C glue (sdk-glue/glue) uses: the interrupt dispatchers
    for name in GLUE_REFS:
        if name not in defined_in:
            raise ConvertError("the C glue uses %s, which nothing defines" % name)
        exported[defined_in[name].file].add(name)

    for it in all_items:
        head = [header.rstrip("\n")]
        if it.kind == "block":
            head.append("; r88asm: .ifused %s" % ", ".join(it.names))
        elif it.kind == "entry":
            head.append("; r88asm: .org $0000 (the linker script puts .text.entry first, at $0000)")
        head.append("")
        head.append('\t.include "sdk_all.inc"')
        data_only = it.kind == "block" and all(symbol_type(it, n) == "@object" for n in it.names)
        if it.kind == "entry":
            section = ".text.entry"
        else:
            section = (".rodata." if data_only else ".text.") + (it.names[0] if it.names else it.labels[0])
        head.append('\t.section %s,"%s",@progbits' % (section, "a" if data_only else "ax"))
        for name in sorted(exported[it.file], key=lambda n: it.labels.index(n) if n in it.labels else 0):
            head.append("\t.globl %s" % name)
            head.append("\t.type %s, %s" % (name, symbol_type(it, name)))
        files[it.file] = "\n".join(head) + "\n" + "\n".join(it.out).rstrip() + "\n"

    # Everything a routine might need, in the SDK's order
    incs = [e["inc"] for e in manifest["files"] if e["inc"] != "misterocket.inc"]
    files["sdk_all.inc"] = header + "; Each libmisterocket source includes this.\n\n" + \
        "".join('\t.include "%s"\n' % inc for inc in incs)
    files["manifest.json"] = json.dumps(manifest, indent=1) + "\n"

    sdk_decl = [d for src, d, _ in parsed if src == "sdk.inc"][0]
    ws = workspace_symbols(sdk_decl)
    files["workspace.s"] = workspace_member(header, ws)
    manifest["workspace"] = "workspace.s"
    files["manifest.json"] = json.dumps(manifest, indent=1) + "\n"

    out = {os.path.join(LIB, k): v for k, v in files.items()}
    for k, v in c_headers(version, parsed, ws).items():
        out[os.path.join(INCLUDE, k)] = v
    return out, manifest


# ---------------------------------------------------------------------------
# C headers
# ---------------------------------------------------------------------------
# C declarations of the workspace variables a program may use, with the
# number of bytes each takes (checked against the workspace). The others
# start with _ (the SDK's own) or are R0-R15 (the pseudo-registers, which
# C code doesn't name).
WORKSPACE_C = {
    "irq_handlers": ("void (*irq_handlers[8])(void)", 16),
    "nmi_handler": ("void (*nmi_handler)(void)", 2),
    "frames": ("volatile uint16_t frames", 2),
    "seed": ("uint16_t seed", 2),
    "joy_held": ("uint8_t joy_held[12]", 12),
    "joy_pressed": ("uint8_t joy_pressed[12]", 12),
    "joy_released": ("uint8_t joy_released[12]", 12),
    "mouse_x": ("uint16_t mouse_x", 2),
    "mouse_y": ("uint16_t mouse_y", 2),
    "mouse_btn": ("uint8_t mouse_btn", 1),
    "mouse_pressed": ("uint8_t mouse_pressed", 1),
    "mouse_wheel": ("int8_t mouse_wheel", 1),
    "mouse_dx": ("int16_t mouse_dx", 2),
    "mouse_dy": ("int16_t mouse_dy", 2),
    "kbd_mods": ("uint8_t kbd_mods", 1),
    "key_presses": ("uint8_t key_presses", 1),
    "text_col": ("uint8_t text_col", 1),
    "text_row": ("uint8_t text_row", 1),
    "text_color": ("uint8_t text_color", 1),
}

C_HEADER = """/* Generated from the MiSTeRocket SDK ({src}) by
 * sdk-glue/tools/convert_sdk.py. Do not edit: change the SDK, then run it again.
 */
"""


def c_comment(comment):
    text = comment[1:].rstrip()
    return "/*" + text.replace("*/", "* /") + " */" if text.strip() else ""


def c_lines(lines, where_ok):
    """Constants and settings as C: NAME = x becomes #define NAME (x), and
    an .ifndef NAME around one becomes #ifndef. .if checks and names that
    start with _ are the library's own and are left out."""
    out = []
    pending = []
    i = 0
    while i < len(lines):
        ln = lines[i]
        if isinstance(ln, tuple):
            pending[:] = []
            i += 1
            continue
        d = ln.directive
        if (ln.kind == "const" and not ln.word.startswith("_")) or \
                (d == ".ifndef" and not ln.rest.strip().startswith("_")):
            out.extend(pending)
        if not (ln.kind is None and ln.label is None):
            pending[:] = []
        if d == ".ifndef":
            # A setting: .ifndef NAME / NAME = value / .endif
            j = i + 1
            body = []
            while not (isinstance(lines[j], Line) and lines[j].directive == ".endif"):
                body.append(lines[j])
                j += 1
            name = ln.rest.strip()
            if not name.startswith("_"):
                out.append("#ifndef " + name)
                out.extend(c_lines(body, where_ok))
                out.append("#endif")
            i = j + 1
            continue
        if d == ".if":
            depth, j = 0, i + 1
            while True:
                dj = lines[j].directive if isinstance(lines[j], Line) else None
                if dj in (".if", ".ifdef", ".ifndef"):
                    depth += 1
                elif dj == ".endif":
                    if depth == 0:
                        break
                    depth -= 1
                j += 1
            i = j + 1
            continue
        if ln.kind == "const":
            if not ln.word.startswith("_"):
                expr = X.emit_c(X.parse(ln.rest, X.R88ASM))
                line = "#define %-16s %s" % (ln.word, expr if re.match(r"^[\w]+$", expr) else "(" + expr + ")")
                if ln.comment:
                    line = line.ljust(40) + " " + c_comment(ln.comment)
                out.append(line.rstrip())
            i += 1
            continue
        if ln.kind is None and ln.label is None:
            # Comments are kept only right above a definition
            if ln.comment:
                pending.append(c_comment(ln.comment))
            else:
                pending[:] = []
                out.append("")
            i += 1
            continue
        i += 1
    return out


def c_headers(version, parsed, workspace):
    """io.h (misterocket.inc) and sdk_defs.h (the SDK's constants, settings
    and workspace variables)."""
    head = C_HEADER.format(src=version)
    files = {}
    for src, decl, _ in parsed:
        if src == "misterocket.inc":
            body = c_lines(decl.lines, True)
            files["io.h"] = (head + "#ifndef MISTEROCKET_IO_H\n#define MISTEROCKET_IO_H\n\n"
                             "#include <stdint.h>\n\n"
                             "/* An I/O register, as a variable: MR_IO8(VID_CTRL) |= 1; */\n"
                             "#define MR_IO8(addr)  (*(volatile uint8_t *)(addr))\n"
                             "#define MR_IO16(addr) (*(volatile uint16_t *)(addr))\n\n"
                             + "\n".join(_tidy(body)) + "\n\n#endif\n")
    defs = []
    for src, decl, _ in parsed:
        if src == "misterocket.inc":
            continue
        lines = [ln for ln in decl.lines if not (isinstance(ln, tuple))]
        body = _tidy(c_lines(lines, False))
        if any(l.startswith("#") for l in body):
            defs.append("/* ---- %s */" % src)
            defs.extend(body)
            defs.append("")
    ws = ["/* ---- The SDK's workspace ($FF00-$FFF9): variables a program may use */"]
    names = sorted(workspace, key=lambda n: workspace[n][0])
    for n in names:
        addr, size = workspace[n]
        if n in WORKSPACE_C:
            decl_c, want = WORKSPACE_C[n]
            if want != size:
                raise ConvertError("workspace %s is %d bytes, but sdk_defs.h declares %d" % (n, size, want))
            ws.append("extern %s;%s/* $%04X */" % (decl_c, " " * max(1, 44 - len(decl_c)), addr))
        elif not n.startswith("_") and not re.match(r"R\d+$", n):
            raise ConvertError("workspace %s has no C declaration in WORKSPACE_C" % n)
    files["sdk_defs.h"] = (head + "#ifndef MISTEROCKET_SDK_DEFS_H\n#define MISTEROCKET_SDK_DEFS_H\n\n"
                           "#include <stdint.h>\n#include <misterocket/io.h>\n\n"
                           "/* The settings below are the ones libmisterocket.a was built with. A\n"
                           " * program that builds its own copy with other settings (as --defsym\n"
                           " * NAME=value) must define the same ones here, with -DNAME=value. */\n\n"
                           + "\n".join(defs) + "\n" + "\n".join(ws) + "\n\n#endif\n")
    return files


def _tidy(lines):
    """No runs of blank lines, and none at the ends."""
    out = []
    for l in lines:
        if l == "" and (not out or out[-1] == ""):
            continue
        out.append(l)
    while out and out[-1] == "":
        out.pop()
    return out


def workspace_symbols(sdk_decl):
    """name -> (address, size) for the workspace labels in sdk.inc."""
    eq = [(e[2], e[1]) for e in sdk_decl.lines if isinstance(e, tuple) and e[0] == "equ"]
    eq.sort()
    out = {}
    for i, (addr, name) in enumerate(eq):
        nxt = eq[i + 1][0] if i + 1 < len(eq) else addr
        out[name] = (addr, nxt - addr)
    return out


# SDK names that sdk-glue/glue's hand-written code uses, which the SDK
# itself doesn't export: they are made global too
GLUE_REFS = ("_sdk_irq", "_sdk_nmi")


def workspace_member(header, workspace):
    """workspace.s: makes the public workspace variables global symbols, so
    that C code (which can't include sdk.inc) can name them."""
    names = [n for n in sorted(workspace, key=lambda n: workspace[n][0]) if n in WORKSPACE_C]
    out = [header.rstrip("\n"),
           "; The workspace variables C code uses (see include/misterocket/sdk_defs.h),",
           "; as absolute global symbols. This file has no code or data: the",
           "; workspace is at fixed addresses, cleared by _sdk_start.",
           "",
           '\t.include "sdk_all.inc"']
    for n in names:
        out.append("\t.globl %s" % n)
        out.append("\t.type %s, @object" % n)
        out.append("\t.size %s, %d" % (n, workspace[n][1]))
    return "\n".join(out) + "\n"


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--sdk", default=DEFAULT_SDK, help="the MiSTeRocket SDK directory")
    ap.add_argument("--out", default=DEFAULT_OUT,
                    help="where to write libmisterocket/ and include/misterocket/ (sdk-glue)")
    ap.add_argument("--check", action="store_true", help="only check that --out is up to date")
    args = ap.parse_args()
    try:
        files, _ = convert(args.sdk)
    except ConvertError as e:
        sys.exit("convert_sdk: %s" % e)
    stale = []
    libdir = os.path.join(args.out, LIB)
    existing = set(os.listdir(libdir)) if os.path.isdir(libdir) else set()
    generated = {os.path.join(LIB, f) for f in existing
                 if f.endswith((".s", ".inc")) or f == "manifest.json"}
    for name, text in sorted(files.items()):
        path = os.path.join(args.out, name)
        old = open(path).read() if os.path.exists(path) else None
        if old != text:
            stale.append(name)
            if not args.check:
                os.makedirs(os.path.dirname(path), exist_ok=True)
                with open(path, "w") as f:
                    f.write(text)
    for name in sorted(generated - set(files)):
        stale.append(name + " (no longer generated)")
        if not args.check:
            os.remove(os.path.join(args.out, name))
    if args.check:
        if stale:
            sys.exit("convert_sdk: out of date: " + ", ".join(stale))
        print("convert_sdk: %d files up to date" % len(files))
    else:
        print("convert_sdk: %d files, %d changed" % (len(files), len(stale)))


if __name__ == "__main__":
    main()
