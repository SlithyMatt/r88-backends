"""Expressions in r88asm syntax and in the GNU assembler syntax of the r88 port.

Both dialects are parsed into the same tree, so an expression can be read in
one and written in the other, or as C:

    tree = parse(text, R88ASM)      # r88asm: $FF, %1010, 'A', x.low, x.high
    gas = emit_gas(tree)            # gas:    0xFF, 0b1010, 65, lo(x), hi(x)
    back = emit_r88(parse(gas, GAS))

The two dialects group operators differently (r88asm puts comparisons below
the bitwise operators and shifts below + and -; gas puts shifts with * and
/, and the bitwise operators above + and -). The emitters only leave out
parentheses where an operator is applied again to its own left-hand result
(a - b - c), which both dialects group the same way, so the written
expression means the same thing in either.

Nodes are tuples:
    ('num', value, radix, digits)   radix 16, 2, 10, or 'c' for a character;
                                digits as written
    ('ident', name)             a symbol; in a macro body, maybe a parameter
    ('cur',)                    the current address (r88asm *, gas .)
    ('un', op, x)               - + ~ !
    ('bin', op, l, r)
    ('lo', x), ('hi', x)        bits 7-0 and 15-8
"""

import re

R88ASM = "r88asm"
GAS = "gas"

# Binding strength, higher binds tighter. All binary operators are left
# associative in both dialects.
PREC = {
    R88ASM: {
        "||": 1, "&&": 2,
        "==": 3, "!=": 3, "<": 3, ">": 3, "<=": 3, ">=": 3,
        "|": 4, "^": 5, "&": 6, "<<": 7, ">>": 7,
        "+": 8, "-": 8, "*": 9, "/": 9,
    },
    # GNU as (gas/expr.c op_rank): * / % << >> above | & ^, above + -,
    # above the comparisons, above && and ||.
    GAS: {
        "||": 2, "&&": 3,
        "==": 5, "!=": 5, "<>": 5, "<": 5, ">": 5, "<=": 5, ">=": 5,
        "+": 7, "-": 7,
        "|": 8, "^": 8, "&": 8,
        "*": 9, "/": 9, "%": 9, "<<": 9, ">>": 9,
    },
}

COMPARISONS = {"==", "!=", "<>", "<", ">", "<=", ">="}
LOGICAL = {"&&", "||"}

_OPS = ["<<", ">>", "<=", ">=", "==", "!=", "<>", "&&", "||",
        "+", "-", "*", "/", "%", "&", "|", "^", "~", "!", "<", ">", "(", ")", ","]

_ESCAPES = {"n": 10, "r": 13, "t": 9, "0": 0, "\\": 92, "'": 39, '"': 34}


class ExprError(Exception):
    pass


def _tokens(text, dialect):
    i, n = 0, len(text)
    out = []
    while i < n:
        ch = text[i]
        if ch in " \t":
            i += 1
            continue
        prev = out[-1] if out else None
        value_before = prev is not None and prev[0] in ("num", "ident", "cur", ")", "suffix")
        if dialect == R88ASM:
            m = re.match(r"\.(low|high)\b", text[i:], re.I)
            if m and value_before:
                out.append(("suffix", m.group(1).lower()))
                i += m.end()
                continue
            if ch == "$":
                m = re.match(r"\$([0-9A-Fa-f]+)", text[i:])
                if not m:
                    raise ExprError("bad hex number in %r" % text)
                out.append(("num", int(m.group(1), 16), 16, m.group(1)))
                i += m.end()
                continue
            if ch == "%" and not value_before:
                m = re.match(r"%([01]+)", text[i:])
                if not m:
                    raise ExprError("bad binary number in %r" % text)
                out.append(("num", int(m.group(1), 2), 2, m.group(1)))
                i += m.end()
                continue
            if ch == "'":
                m = re.match(r"'(\\.|[^\\'])'", text[i:])
                if not m:
                    raise ExprError("bad character constant in %r" % text)
                c = m.group(1)
                v = _ESCAPES[c[1]] if c.startswith("\\") else ord(c)
                out.append(("num", v, "c", c))
                i += m.end()
                continue
            if ch == "*" and not value_before:
                out.append(("cur",))
                i += 1
                continue
            m = re.match(r"@?[A-Za-z_][A-Za-z0-9_]*", text[i:])
            if m and not ch.isdigit():
                out.append(("ident", m.group(0)))
                i += m.end()
                continue
        else:
            # gas: macro parameters (\name, \name\(), local labels with \@
            m = re.match(r"(\.L)?\\?[A-Za-z_][A-Za-z0-9_]*(\\@)?(\\\(\))?", text[i:])
            if m and not ch.isdigit() and (ch != "." or text[i:].startswith(".L")):
                name = m.group(0)
                if name.endswith("\\()"):
                    name = name[:-3]
                if name in ("lo", "hi") and text[i + m.end():].lstrip().startswith("("):
                    out.append(("func", name))
                else:
                    out.append(("ident", name))
                i += m.end()
                continue
            if ch == "." and not value_before:
                out.append(("cur",))
                i += 1
                continue
        m = re.match(r"0[xX]([0-9A-Fa-f]+)", text[i:])
        if m:
            out.append(("num", int(m.group(1), 16), 16, m.group(1)))
            i += m.end()
            continue
        m = re.match(r"0[bB]([01]+)", text[i:])
        if m:
            out.append(("num", int(m.group(1), 2), 2, m.group(1)))
            i += m.end()
            continue
        m = re.match(r"[0-9]+", text[i:])
        if m:
            out.append(("num", int(m.group(0)), 10, m.group(0)))
            i += m.end()
            continue
        for op in _OPS:
            if text.startswith(op, i):
                if op in ("%", "<>") and dialect == R88ASM:
                    raise ExprError("%s is not an r88asm operator: %r" % (op, text))
                out.append((op,) if op in ("(", ")", ",") else ("op", op))
                i += len(op)
                break
        else:
            raise ExprError("unexpected %r in %r" % (text[i:], text))
    return out


class _Parser:
    def __init__(self, text, dialect):
        self.text = text
        self.dialect = dialect
        self.toks = _tokens(text, dialect)
        self.pos = 0
        self.prec = PREC[dialect]

    def peek(self):
        return self.toks[self.pos] if self.pos < len(self.toks) else None

    def take(self):
        t = self.peek()
        self.pos += 1
        return t

    def expr(self, min_prec=1):
        left = self.unary()
        while True:
            t = self.peek()
            if not t or t[0] != "op" or t[1] not in self.prec:
                return left
            p = self.prec[t[1]]
            if p < min_prec:
                return left
            self.take()
            right = self.expr(p + 1)
            left = ("bin", t[1], left, right)

    def unary(self):
        t = self.peek()
        if t and t[0] == "op" and t[1] in ("-", "+", "~", "!"):
            self.take()
            return ("un", t[1], self.unary())
        return self.postfix(self.primary())

    def postfix(self, x):
        while self.peek() and self.peek()[0] == "suffix":
            x = ("lo" if self.take()[1] == "low" else "hi", x)
        return x

    def primary(self):
        t = self.take()
        if t is None:
            raise ExprError("expression ends early: %r" % self.text)
        if t[0] == "num":
            return ("num", t[1], t[2], t[3])
        if t[0] == "ident":
            return ("ident", t[1])
        if t[0] == "cur":
            return ("cur",)
        if t[0] == "func":
            if self.take() != ("(",):
                raise ExprError("expected ( after %s in %r" % (t[1], self.text))
            x = self.expr()
            if self.take() != (")",):
                raise ExprError("expected ) in %r" % self.text)
            return (t[1], x)
        if t[0] == "(":
            x = self.expr()
            if self.take() != (")",):
                raise ExprError("expected ) in %r" % self.text)
            return x
        raise ExprError("unexpected %r in %r" % (t, self.text))


def parse(text, dialect):
    p = _Parser(text, dialect)
    x = p.expr()
    if p.peek() is not None:
        raise ExprError("unexpected %r at the end of %r" % (p.peek(), text))
    return x


# ---------------------------------------------------------------------------
# Writing
# ---------------------------------------------------------------------------
def _bin_child(child, parent_op, is_left, emit):
    """A binary operator's operand, in parentheses unless it is the same
    operator applied on the left (which both dialects group the same way)."""
    s = emit(child)
    if child[0] == "bin" and not (is_left and child[1] == parent_op):
        return "(" + s + ")"
    return s


def _num(node, dialect):
    """A number with the digits it was written with."""
    _, value, radix, digits = node
    if radix == 16:
        return ("$" if dialect == R88ASM else "0x") + digits
    if radix == 2:
        return ("%" if dialect == R88ASM else "0b") + digits
    if radix == "c":
        return str(value)
    return digits


def emit_gas(node, params=(), compact=False):
    """Write a tree in gas syntax. Identifiers in `params` are macro
    parameters, written \\name, in parentheses unless they are the whole
    expression (r88asm substitutes an expression argument in parentheses)."""
    sp = "" if compact else " "

    def go(x, root=False):
        k = x[0]
        if k == "num":
            # Characters become numbers: GNU as spells them 'c, not 'c'
            return _num(x, GAS)
        if k == "ident":
            name = x[1]
            if name.startswith("@"):
                return ".L" + name[1:] + "\\@"
            if name in params:
                return "\\" + name if root else "(\\" + name + ")"
            return name
        if k == "cur":
            return "."
        if k in ("lo", "hi"):
            return k + "(" + go(x[1], root=True) + ")"
        if k == "un":
            inner = go(x[2])
            if x[2][0] == "bin":
                inner = "(" + inner + ")"
            if x[1] == "~":
                # r88asm inverts 16 bits; gas inverts all of its bits
                return "(~" + inner + sp + "&" + sp + "0xFFFF)"
            if x[1] == "!":
                return "(" + inner + sp + "==" + sp + "0)"
            return x[1] + inner
        if k == "bin":
            l = _bin_child(x[2], x[1], True, go)
            r = _bin_child(x[3], x[1], False, go)
            return l + sp + x[1] + sp + r
        raise ExprError("can't write %r" % (x,))

    return go(node, root=True)


def emit_r88(node):
    """Write a tree read from GNU as syntax in r88asm syntax, with the value
    GNU as gives it (used to check a conversion by turning it back)."""
    def go(x, root=False):
        k = x[0]
        if k == "num":
            return _num(x, R88ASM)
        if k == "ident":
            name = x[1]
            m = re.match(r"\.L(\w+)\\@$", name)
            if m:
                return "@" + m.group(1)
            if name.startswith("\\"):
                return name[1:]
            return name
        if k == "cur":
            return "*"
        if k in ("lo", "hi"):
            inner = go(x[1])
            if x[1][0] not in ("ident", "num"):
                inner = "(" + inner + ")"
            return inner + (".low" if k == "lo" else ".high")
        if k == "un":
            inner = go(x[2])
            if x[2][0] == "bin":
                inner = "(" + inner + ")"
            if x[1] == "~":
                # GNU as inverts every bit and r88asm 16: -x - 1 is the
                # same value as GNU as's ~x
                return "(-" + inner + " - 1)"
            return x[1] + inner
        if k == "bin":
            if x[1] in ("%", "<>"):
                raise ExprError("%s has no r88asm equivalent" % x[1])
            l = _bin_child(x[2], x[1], True, go)
            r = _bin_child(x[3], x[1], False, go)
            return l + " " + x[1] + " " + r
        raise ExprError("can't write %r" % (x,))

    return go(node, root=True)


def emit_c(node):
    """Write a tree as a C constant expression (for the headers)."""
    def go(x):
        k = x[0]
        if k == "num":
            v = x[1]
            if x[2] == 16:
                return "0x" + x[3]
            if x[2] == 2:
                return "0x%02X" % v
            return str(v)
        if k == "ident":
            return x[1]
        if k == "lo":
            return "((" + go(x[1]) + ") & 0xFF)"
        if k == "hi":
            return "(((" + go(x[1]) + ") >> 8) & 0xFF)"
        if k == "un":
            inner = go(x[2])
            if x[1] == "~":
                return "(~(" + inner + ") & 0xFFFF)"
            return x[1] + "(" + inner + ")"
        if k == "bin":
            l, r = go(x[2]), go(x[3])
            if x[2][0] == "bin":
                l = "(" + l + ")"
            if x[3][0] == "bin":
                r = "(" + r + ")"
            return l + " " + x[1] + " " + r
        raise ExprError("can't write %r as C" % (x,))

    return go(node)


def idents(node):
    """The symbol names an expression uses."""
    out = set()

    def go(x):
        if x[0] == "ident":
            out.add(x[1])
        for c in x[1:]:
            if isinstance(c, tuple):
                go(c)

    go(node)
    return out


def uses_truth_value(node):
    """True if a comparison or logical operator's value is used as a number
    (r88asm gives 1 for true and GNU as gives -1, so only their truth can be
    relied on)."""
    def go(x, ok):
        if x[0] == "bin":
            truthy = x[1] in COMPARISONS or x[1] in LOGICAL
            if truthy and not ok:
                return True
            sub_ok = x[1] in LOGICAL
            return go(x[2], sub_ok) or go(x[3], sub_ok)
        if x[0] == "un":
            if x[1] == "!" and not ok:
                return True
            return go(x[2], x[1] == "!")
        for c in x[1:]:
            if isinstance(c, tuple) and go(c, False):
                return True
        return False

    return go(node, True)


def evaluate(node, symbols, cur=0, dialect=R88ASM):
    """The value of a tree, for tests, as the dialect it was read from
    computes it: r88asm's ~ inverts 16 bits and GNU as's every bit, and
    r88asm's comparisons give 1 for true and GNU as's -1."""
    def ev(x):
        return evaluate(x, symbols, cur, dialect)
    k = node[0]
    if k == "num":
        return node[1]
    if k == "ident":
        return symbols[node[1]]
    if k == "cur":
        return cur
    if k == "lo":
        return ev(node[1]) & 0xFF
    if k == "hi":
        return (ev(node[1]) >> 8) & 0xFF
    if k == "un":
        v = ev(node[2])
        if node[1] == "~":
            return ~v & 0xFFFF if dialect == R88ASM else ~v
        return {"-": -v, "+": v, "!": int(v == 0)}[node[1]]
    a, b = ev(node[2]), ev(node[3])
    op = node[1]
    if op in ("<<", ">>") and not 0 <= b < 64:
        raise OverflowError("shift by %d" % b)
    if op in ("/", "%") and b == 0:
        raise ValueError("division by 0")
    fn = {
        "+": lambda: a + b, "-": lambda: a - b, "*": lambda: a * b,
        "/": lambda: abs(a) // abs(b) * (1 if (a < 0) == (b < 0) else -1),
        "%": lambda: a - b * (abs(a) // abs(b) * (1 if (a < 0) == (b < 0) else -1)),
        "<<": lambda: a << b, ">>": lambda: a >> b,
        "&": lambda: a & b, "|": lambda: a | b, "^": lambda: a ^ b,
        "==": lambda: a == b, "!=": lambda: a != b, "<>": lambda: a != b,
        "<": lambda: a < b, ">": lambda: a > b, "<=": lambda: a <= b, ">=": lambda: a >= b,
        "&&": lambda: bool(a and b), "||": lambda: bool(a or b),
    }
    v = int(fn[op]())
    if op in COMPARISONS and dialect == GAS:
        v = -v
    return v
