#!/usr/bin/env python3
"""Check the call-frame information of both compilers at every instruction.

    python3 tests/debug/test_unwind.py [--llvm DIR] [--install DIR]
        [--misterocket DIR] [--compiler {gcc,clang,both}] [--gcc FILE]
        [--clang FILE] [-v]

unwind.c, built at several optimization levels, is run on mremu an
instruction at a time through its GDB stub. A shadow stack follows the
calls and returns; at each instruction, the call-frame information must
unwind to it: each frame's CFA, its return address, and __r8-__r15 as the
callers had them, from the innermost function to main. Functions without
call-frame information (the runtime's assembly) are only checked from
their callers on.

Static frames keep __r8-__r15 at addresses that aren't anywhere from the
CFA, so that the call-frame information can't say where: for them, those
aren't checked.

One instruction is left out: the RTS that makes a call through a pointer.
Its row is also the one looked up for the call's return address, where SP
is 4 higher, and that's the one that counts.
"""

import argparse
import bisect
import collections
import os
import re
import socket
import subprocess
import sys
import tempfile
import time

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
WORKSPACE = os.path.dirname(REPO)
SOURCE = os.path.join(HERE, "unwind.c")
RTS = 0xf2
STEPS = 60000


class Remote:
    """mremu, stopped, through its GDB stub."""

    def __init__(self, mremu, program):
        with socket.socket() as s:
            s.bind(("127.0.0.1", 0))
            port = s.getsockname()[1]
        self.process = subprocess.Popen(
            [mremu, "--headless", "--no-save", "--semihost", "--gdb",
             str(port), program], stdout=subprocess.DEVNULL)
        deadline = time.monotonic() + 10
        while True:
            try:
                self.sock = socket.create_connection(("127.0.0.1", port), 10)
                break
            except OSError:
                if time.monotonic() > deadline:
                    self.process.kill()
                    raise
                time.sleep(0.02)
        self.sock.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
        self.file = self.sock.makefile("rb")

    def close(self):
        self.sock.close()
        self.process.kill()
        self.process.wait()

    def ask(self, command):
        data = command.encode()
        self.sock.sendall(b"$%s#%02x" % (data, sum(data) & 0xff))
        if self.file.read(1) != b"+":
            raise RuntimeError("mremu rejected " + command)
        reply = bytearray()
        while (c := self.file.read(1)) != b"#":
            if not c:
                raise RuntimeError("mremu closed the connection")
            reply += c
        self.file.read(2)
        return reply[1:].decode()

    def memory(self, address, length):
        return bytes.fromhex(self.ask("m%x,%x" % (address, length)))

    def registers(self):
        g = bytes.fromhex(self.ask("g"))
        word = lambda i: g[i] | g[i + 1] << 8
        return word(10), word(7), [word(12 + 2 * i) for i in range(16)]


def run(*command):
    r = subprocess.run(command, capture_output=True, text=True)
    if r.returncode:
        raise RuntimeError("%s\n%s" % (" ".join(command), r.stdout + r.stderr))
    return r.stdout


def read_rows(readelf, elf):
    """The FDEs' rows: their addresses, and (CFA register, offset,
    {register: offset from the CFA}) or None past a function's end."""
    rows = {}
    ends = set()
    columns = None
    in_fde = False
    for line in run(readelf, "-wF", elf).splitlines():
        m = re.search(r" FDE .*pc=([0-9a-f]+)\.\.([0-9a-f]+)", line)
        if m or " CIE " in line:
            in_fde = bool(m)
            if m:
                ends.add(int(m.group(2), 16))
                start = int(m.group(1), 16)
                rows.setdefault(start, (5, 2, {7: -2}))
            continue
        if not in_fde:
            continue
        f = line.split()
        if f[:2] == ["LOC", "CFA"]:
            columns = f[2:]
        elif f and columns and re.fullmatch(r"[0-9a-f]{8,}", f[0]):
            m = re.fullmatch(r"r(\d+)(?: \(\w+\))?\+(\d+)", f[1])
            saved = {}
            for column, rule in zip(columns, f[2:]):
                if rule.startswith("c"):
                    n = 7 if column == "ra" else int(re.match(r"r(\d+)", column).group(1))
                    saved[n] = int(rule[1:] or 0)
            rows[int(f[0], 16)] = (int(m.group(1)), int(m.group(2)), saved)
    for end in ends:
        rows.setdefault(end, None)
    addresses = sorted(rows)
    return addresses, [rows[a] for a in addresses]


Call = collections.namedtuple("Call", "ret sp kept")


def check(remote, main, rows, names, registers, verbose):
    """Step through main, checking __r8-__r15 if REGISTERS. (Places checked,
    problems)"""
    addresses, contents = rows

    def row_at(address):
        i = bisect.bisect_right(addresses, address) - 1
        return contents[i] if i >= 0 else None

    def name_at(address):
        i = bisect.bisect_right(names, (address, "\x7f")) - 1
        return "%s+%d" % (names[i][1], address - names[i][0]) if i >= 0 else "?"

    remote.ask("Z0,%x,1" % main)
    if not remote.ask("c").startswith("T05"):
        raise RuntimeError("main isn't reached")
    remote.ask("z0,%x,1" % main)
    pc, sp, regs = remote.registers()
    top = remote.memory(sp, 2)
    stack = [Call(top[0] | top[1] << 8, sp + 2, regs[8:])]
    problems = {}
    checked = set()
    for step in range(STEPS):
        code = remote.memory(pc, 1)[0]
        memory = remote.memory(sp, stack[0].sp - sp)
        word = lambda a: (memory[a - sp] | memory[a - sp + 1] << 8
                          if 0 <= a - sp < len(memory) - 1 else None)
        # A call through a pointer?
        pointer_call = code == RTS and word(sp + 2) == pc + 1

        known, at, down, live = False, pc, sp, dict(enumerate(regs))
        for level in range(len(stack) - 1, -1, -1):
            call = stack[level]
            innermost = level == len(stack) - 1
            row = row_at(at if innermost else at - 1)
            if innermost and (row is None or pointer_call):
                if pointer_call:
                    break
                live.update(enumerate(call.kept, 8))
            elif row is None:
                break           # _start's side
            else:
                base, offset, saved = row
                cfa = (down if base == 5 else live[base - 16]) + offset
                problem = None
                if cfa != call.sp:
                    problem = "CFA off by %d" % (cfa - call.sp)
                elif word(cfa + saved.get(7, -2)) != call.ret:
                    problem = "wrong return address"
                else:
                    for r, o in saved.items():
                        if 24 <= r < 32:
                            live[r - 16] = word(cfa + o)
                    for i in range(8, 16) if registers else ():
                        if live[i] != call.kept[i - 8]:
                            problem = "__r%d of the caller is wrong" % i
                checked.add((at, innermost))
                if problem:
                    problems.setdefault(
                        (at, problem), "%s: %s%s" % (name_at(at), problem,
                        "" if innermost else " (from %s)" % name_at(pc)))
                    if verbose > 1:
                        print(step, problems[at, problem])
                    if problem[0] != "_":
                        break
                    live.update(enumerate(call.kept, 8))
            at, down = call.ret, call.sp

        old_pc, old_sp, old_regs = pc, sp, regs
        remote.ask("s")
        pc, sp, regs = remote.registers()
        if pointer_call:
            stack.append(Call(old_pc + 1, old_sp + 4, old_regs[8:]))
        elif sp == old_sp - 2 and pc not in (old_pc + 1, old_pc + 2):
            top = remote.memory(sp, 2)
            ret = top[0] | top[1] << 8
            if ret - old_pc in (2, 3):
                stack.append(Call(ret, old_sp, old_regs[8:]))
        # Returns, and the runtime's routines that pull their return address
        while sp > stack[-1].sp - 2:
            stack.pop()
            if not stack:
                return len(checked), list(problems.values())
    raise RuntimeError("main doesn't return in %d instructions" % STEPS)


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    build = os.path.join(WORKSPACE, "r88-build")
    parser.add_argument("--llvm", default=os.path.join(build, "llvm"))
    parser.add_argument("--install", default=os.path.join(build, "install"))
    parser.add_argument("--misterocket", default=os.path.join(WORKSPACE, "misterocket"))
    parser.add_argument("--compiler", choices=("gcc", "clang", "both"),
                        default="both")
    parser.add_argument("--gcc")
    parser.add_argument("--clang")
    parser.add_argument("-v", "--verbose", action="count", default=0)
    args = parser.parse_args()
    tools = os.path.join(args.install, "bin")
    os.environ["PATH"] = tools + os.pathsep + os.environ["PATH"]
    tool = lambda name: os.path.join(tools, "r88-elf-" + name)
    mremu = os.path.join(args.misterocket, "emu", "mremu")

    gcc = [args.gcc or tool("gcc")]
    # Clang can't yet compile alloca's stack restores
    clang = [args.clang or os.path.join(args.llvm, "bin", "clang"),
             "--target=r88", "-DNO_ALLOCA"]
    builds = []
    if args.compiler != "clang":
        builds += [("GCC", gcc + [o]) for o in ("-O0", "-O1", "-O2", "-Os")]
        builds += [("GCC", gcc + ["-O2", "-mstatic-frames", "-DSTATIC_FRAMES"])]
    if args.compiler != "gcc":
        builds += [("Clang", clang + [o]) for o in ("-O0", "-O1", "-O2", "-Os")]
        builds += [("Clang", clang + ["-O2", "-mllvm", "-r88-static-frames",
                                      "-DSTATIC_FRAMES"])]

    passed = failed = 0
    for name, command in builds:
        what = "%s %s" % (name, " ".join(command[1:]).replace(
            "--target=r88 -DNO_ALLOCA ", ""))
        with tempfile.TemporaryDirectory(prefix="r88-unwind-") as work:
            elf, program = (os.path.join(work, "unwind" + e) for e in (".elf", ".R88"))
            try:
                run(*command, "-g", "-w", "-o", elf, SOURCE)
                run(tool("objcopy"), "-O", "binary", elf, program)
                names = sorted((int(a, 16), n) for a, t, n in re.findall(
                    r"^([0-9a-f]+) ([tT]) (\S+)$", run(tool("nm"), elf), re.M)
                    if not n.startswith("."))
                start = next(a for a, n in names if n == "main")
                remote = Remote(mremu, program)
                try:
                    checked, problems = check(
                        remote, start, read_rows(tool("readelf"), elf),
                        names, "-DSTATIC_FRAMES" not in command,
                        args.verbose)
                finally:
                    remote.close()
            except RuntimeError as e:
                checked, problems = 0, [str(e)]
        if problems:
            failed += 1
            print("FAIL: %s: %d of %d places" % (what, len(problems), checked))
            for problem in problems if args.verbose else problems[:5]:
                print("    " + problem)
        else:
            passed += 1
            if args.verbose:
                print("ok: %s: %d places" % (what, checked))
    print("%d passed, %d failed" % (passed, failed))
    return bool(failed)


if __name__ == "__main__":
    sys.exit(main())
