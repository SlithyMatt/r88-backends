#!/usr/bin/env python3
"""Code generation tests: compile C programs with Clang, link them with the
Clang driver (which runs r88-bank and r88-elf-ld) against a sysroot of the
runtime (runtime/) and bsp/, and run them on mremu with --semihost. A
program passes when it exits with code 0. With --compiler gcc it is the
same with r88-elf-gcc, which links through bsp/r88-ld; the runtime is then
built with GCC too.

The programs are tests/codegen/c/*.c, and the GCC torture tests
(gcc.c-torture/execute) named in tests/codegen/torture.txt, each at the
optimization levels on its line there. Then a generated C program too big
for the flat layout, which r88-bank (bsp/) spreads over code banks.

    python3 tests/codegen/test_codegen.py [--llvm DIR] [--tools DIR]
        [--misterocket DIR] [--gcc DIR] [--compiler gcc [--install DIR]] [-j N]
    python3 tests/codegen/test_codegen.py --survey [--update] [...]

--survey runs every torture test at -O0 and -O2 and counts the outcomes;
--update then rewrites torture.txt with the ones that pass. --llvm is
LLVM's build directory (default ../r88-build/llvm), --tools binutils' as
for tests/encoding/test_encoding.py, --gcc a GCC source tree (default
../gcc; a sparse checkout of gcc/testsuite/gcc.c-torture is enough),
--install where r88-elf-gcc is installed (default ../r88-build/install).
"""

import argparse
import concurrent.futures
import glob
import os
import re
import shlex
import signal
import subprocess
import sys
import tempfile
import threading
import time

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
WORKSPACE = os.path.dirname(REPO)
RUNTIME = os.path.join(REPO, "runtime")
LIST = os.path.join(HERE, "torture.txt")
LEVELS = ["-O0", "-O2"]
EOT = "\x04"  # what a test build of _exit writes first (runtime/crt0.s)

# How the torture tests are compiled: as GCC's harness does, in the
# default C (gnu17) with warnings off, and with the old C that GCC accepts
# with -fpermissive (implicit declarations, implicit int) taken as warnings
TORTURE_FLAGS = ["-w", "-std=gnu17", "-DSTACK_SIZE=%d" % 4096,
                 "-Wno-error=implicit-function-declaration", "-Wno-error=implicit-int",
                 "-Wno-error=int-conversion", "-Wno-error=incompatible-pointer-types",
                 "-Wno-error=return-mismatch", "-Wno-error=deprecated-non-prototype",
                 "-fno-builtin-abort", "-fno-builtin-exit"]
FRAMES = 7200  # 120 emulated seconds: some tests run that long at -O0

# What the target lacks, of the features (DejaGnu "effective targets") that
# torture tests require
UNSUPPORTED = {"int32plus", "int32", "int128", "ptr32plus", "size32plus", "lp64",
               "trampolines", "untyped_assembly", "fileio", "mmap",
               "unwrapped", "dfp", "dfprt", "run_expensive_tests", "c99_runtime",
               "sync_int_long", "sync_char_short", "alloca"}
# Targets like this one in what the tests skip them for: small memory (avr,
# msp430), alignment 1 (pdp11), no I/O (freestanding)
LIKE = ("avr", "msp430", "pdp11", "freestanding", "size20plus", "size32plus")
STACK = 4096  # Stack bytes a test may need
# The options tests add that mean something to Clang
CLANG_FLAGS = {"-fwrapv", "-fno-strict-aliasing", "-fno-inline", "-ffast-math",
               "-fgnu89-inline", "-fno-trapping-math", "-fomit-frame-pointer",
               "-fno-builtin-abort"}


def directives(src):
    """Whether a torture test applies here, and the options it adds"""
    flags = []
    with open(src, errors="replace") as f:
        text = f.read()
    for m in re.finditer(r"\{\s*dg-([a-z-]+)(.*?)\}\s*\*/", text, re.S):
        kind, rest = m.group(1), m.group(2)
        if kind == "require-effective-target":
            if rest.split()[0] in UNSUPPORTED:
                return False, []
        elif kind == "skip-if":
            sel = rest.split('"')[2] if rest.count('"') >= 2 else rest
            if any(t in sel for t in LIKE):
                return False, []
        elif kind == "require-stack-size":
            n = re.search(r"\d+", rest)
            if n and int(n.group()) > STACK:
                return False, []
        elif kind in ("options", "additional-options"):
            # "options", or the list form { "options" }
            q = re.match(r'\s*\{?\s*"([^"]*)"\s*\}?\s*(.*)', rest, re.S)
            if q and "target" not in q.group(2):
                flags += [o for o in q.group(1).split()
                          if o in CLANG_FLAGS or o.startswith(("-D", "-U", "-std="))]
    return True, flags


MEMORY_KB = 2 * 1024 * 1024  # What one compile or run may use
TIMEOUT = 60  # Seconds


def group_rss(pgid):
    """Kilobytes the process group pgid has resident"""
    out = subprocess.run(["ps", "-axo", "pgid=,rss="], capture_output=True,
                         text=True).stdout
    return sum(int(f[1]) for f in (line.split() for line in out.splitlines())
               if len(f) == 2 and f[0] == str(pgid))


def run(cmd, timeout=TIMEOUT):
    """Run cmd; its exit code (None if it was stopped), output and errors.
    A compiler bug can make a compile loop and eat memory without bound, so
    each command runs in its own process group, which is killed if it runs
    past timeout or uses more than MEMORY_KB."""
    p = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                         text=True, errors="replace", start_new_session=True)
    result = []
    reader = threading.Thread(target=lambda: result.append(p.communicate()))
    reader.start()
    start, why = time.time(), None
    while reader.is_alive():
        reader.join(0.25)
        if not reader.is_alive():
            break
        if time.time() - start > timeout:
            why = "timed out"
        elif group_rss(p.pid) > MEMORY_KB:
            why = "used more than %d MB" % (MEMORY_KB // 1024)
        if why:
            try:
                os.killpg(p.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
            reader.join()
            return None, "", why
    out, err = result[0]
    return p.returncode, out, err.strip()


def first_error(err):
    """The line of a compiler's errors that says what went wrong"""
    lines = err.splitlines()
    for line in lines:
        if "error" in line or "Assertion" in line or "UNREACHABLE" in line:
            return line.strip()
    return lines[-1] if lines else "?"


def soft_float():
    """Clang's soft float routines: the compiler-rt files that
    scripts/build-runtime.sh lists"""
    text = open(os.path.join(REPO, "scripts", "build-runtime.sh")).read()
    m = re.search(r'SOFT_FLOAT="([^"]*)"', text)
    return m.group(1).split()


class Tools:
    def __init__(self, args):
        def pick(installed, built):
            a, b = os.path.join(args.tools, installed), os.path.join(args.tools, built)
            for c in (a, a + ".exe"):   # a Windows build has .exe, and libtool's wrappers need it named
                if os.path.exists(c):
                    return c
            return b + ".exe" if os.path.exists(b + ".exe") else b
        self.gcc = args.compiler == "gcc"
        self.cflags = shlex.split(args.cflags)
        if self.gcc:
            self.cc = [os.path.join(args.install, "bin", "r88-elf-gcc")]
        else:
            self.cc = [os.path.join(args.llvm, "bin", "clang"), "--target=r88"]
        self.as_ = pick("r88-elf-as", "gas/as-new")
        self.ld = pick("r88-elf-ld", "ld/ld-new")
        self.ar = pick("r88-elf-ar", "binutils/ar")
        self.objcopy = pick("r88-elf-objcopy", "binutils/objcopy")
        self.objdump = pick("r88-elf-objdump", "binutils/objdump")
        self.emu = os.path.join(args.misterocket, "emu", "mremu")
        # Where the C library is installed, and compiler-rt's sources
        if self.gcc:
            self.libc = os.path.join(args.install, "r88-elf", "lib")
        else:
            self.libc = os.path.join(args.llvm, "r88-elf", "lib")
        self.builtins = os.path.join(WORKSPACE, "llvm-project", "compiler-rt", "lib", "builtins")

    def build_runtime(self, work):
        """A sysroot for the driver, as scripts/build-runtime.sh installs
        but with the test build of crt0.o; None and the error if it doesn't
        build."""
        sysroot = os.path.join(work, "sysroot")
        for d in ("lib", "bin", "include"):
            os.makedirs(os.path.join(sysroot, d))
        os.symlink(os.path.join(REPO, "bsp"), os.path.join(sysroot, "lib", "bsp"))
        os.symlink(os.path.abspath(self.ld), os.path.join(sysroot, "bin", "r88-elf-ld"))
        os.symlink(os.path.join(REPO, "bsp", "r88-ld"), os.path.join(sysroot, "bin", "r88-ld"))
        os.environ["R88_LD"] = os.path.abspath(self.ld)  # for r88-ld
        crt0 = os.path.join(sysroot, "lib", "crt0.o")
        rc, _, err = run([self.as_, "--defsym", "__r88_test=1", "-o", crt0,
                          os.path.join(RUNTIME, "crt0.s")])
        if rc:
            return None, "crt0.s: " + err
        # libr88rt: runtime/*.s (and *.c, if any), and for Clang,
        # compiler-rt's powers and runtime/clang, as scripts/build-runtime.sh
        # builds it
        objs = []
        sources = sorted(glob.glob(os.path.join(RUNTIME, "*.c")))
        sources += [s for s in sorted(glob.glob(os.path.join(RUNTIME, "*.s")))
                    if not s.endswith("crt0.s")]
        if not self.gcc:
            sources += [os.path.join(self.builtins, f + ".c") for f in soft_float()]
            sources += sorted(glob.glob(os.path.join(RUNTIME, "clang", "*.c")))
            sources += sorted(glob.glob(os.path.join(RUNTIME, "clang", "*.s")))
        for src in sources:
            o = os.path.join(work, "rt_" + os.path.basename(src)[:-2] + ".o")
            if src.endswith(".s"):
                rc, _, err = run([self.as_, "-o", o, src])
            else:
                rc, _, err = run(self.cc + ["-Os", "-ffreestanding", "-c", "-o", o, src])
            if rc:
                return None, "%s: %s" % (os.path.basename(src), err[-300:])
            objs.append(o)
        lib = os.path.join(sysroot, "lib", "libr88rt.a")
        rc, _, err = run([self.ar, "rcs", lib] + objs)
        if rc:
            return None, "ar: " + err

        # libmisterocket, for the misterocket board's default link
        objs = []
        sdk = os.path.join(REPO, "sdk-glue")
        for src in sorted(glob.glob(os.path.join(sdk, "libmisterocket", "*.s")) +
                          glob.glob(os.path.join(sdk, "wrappers", "*.s")) +
                          glob.glob(os.path.join(sdk, "glue", "*.s"))):
            if src.endswith(os.sep + "entry.s"):
                continue
            o = os.path.join(work, "sdk_%s_%s.o" % (os.path.basename(os.path.dirname(src)),
                                                   os.path.basename(src)[:-2]))
            rc, _, err = run([self.as_, "-I", os.path.join(sdk, "libmisterocket"), "-o", o, src])
            if rc:
                return None, "%s: %s" % (os.path.basename(src), err[-300:])
            objs.append(o)
        rc, _, err = run([self.ar, "rcs", os.path.join(sysroot, "lib", "libmisterocket.a")] + objs)
        if rc:
            return None, "ar: " + err

        # The C library, as scripts/build-libc.sh installed it for this
        # compiler
        for name in ("libc.a", "libm.a"):
            path = os.path.join(self.libc, name)
            if not os.path.exists(path):
                return None, "no %s: run scripts/build-libc.sh %s" % (
                    path, "gcc" if self.gcc else "clang")
            os.symlink(path, os.path.join(sysroot, "lib", name))
        return sysroot, None

    def link(self, sysroot, obj, elf):
        """Link with the driver; its exit code and errors"""
        if self.gcc:
            # -B: crt0.o and libr88rt.a from the sysroot, and r88-ld
            lib, bin_ = os.path.join(sysroot, "lib"), os.path.join(sysroot, "bin")
            cmd = self.cc + ["-B" + lib + "/", "-B" + bin_ + "/", "-L" + lib]
        else:
            cmd = self.cc + ["--sysroot=" + sysroot]
        rc, _, err = run(cmd + ["-o", elf, obj])
        return rc, err

    def build_and_run(self, rt, work, src, level, flags):
        """The outcome of compiling, linking and running src at level:
        "pass", or what went wrong."""
        name = "%s%s" % (os.path.basename(src)[:-2], level)
        base = os.path.join(work, name)
        rc, _, err = run(self.cc + [level, "-c", "-o", base + ".o", src] + flags + self.cflags)
        if rc is None or rc:
            return "compile: " + first_error(err)
        rc, err = self.link(rt, base + ".o", base + ".elf")
        if rc:
            return "link: " + (first_error(err) if err else "?")
        rc, _, err = run([self.objcopy, "-O", "binary", base + ".elf", base + ".R88"])
        if rc:
            return "objcopy: " + err
        rc, out, err = run([self.emu, "--headless", "--no-save", "--semihost",
                            "--frames", str(FRAMES), base + ".R88"])
        if rc is None or not out.endswith(EOT):
            return "run: no exit"
        if rc:
            return "run: exit %d" % rc
        return "pass"


# The banked program: N functions of about 500 bytes, which main calls in
# turn; f_fixed in the main bank, f_pinned in bank 20, and f_ptr called
# through a pointer, which is its bank stub. f_va (variadic) and f_stk (an
# argument on the stack) are as big, but stay in the main bank (ABI.md 3)
N, STEPS = 150, 40


def banked_source():
    """The program's C source, and what main must compute"""
    out = ["#include <stdarg.h>", "typedef unsigned int u16;",
           "volatile unsigned char sink[8];",
           "__attribute__((fixed, noinline)) u16 f_fixed(u16 x) { return x ^ 0x5a5a; }",
           "__attribute__((bank(20), noinline)) u16 f_pinned(u16 x) { return x + 1000; }",
           "u16 f_ptr(u16 x) { return x - 77; }",
           "u16 (*volatile fp)(u16) = f_ptr;"]
    for i in range(N):
        out.append("u16 f%d(u16 x);" % i)
    def steps(i, x):
        body = []
        for k in range(STEPS):
            a, b = (i * 131 + k * 17) & 0xFFFF, (i * 7 + k * 251) & 0xFFFF
            body.append("  x ^= %du; x += %du; sink[%d] = (unsigned char)x;" % (a, b, k & 7))
            x = ((x ^ a) + b) & 0xFFFF
        return "\n".join(body), x

    x = 1
    for i in range(N):
        body, x = steps(i, x)
        out.append("__attribute__((noinline)) u16 f%d(u16 x) {\n%s\n  return x;\n}"
                   % (i, body))
    x = (((x ^ 0x5a5a) + 1000) - 77) & 0xFFFF
    body, x = steps(N, x)
    out.append("__attribute__((noinline)) u16 f_va(u16 n, ...) {\n"
               "  va_list ap;\n  va_start(ap, n);\n  u16 x = va_arg(ap, u16);\n"
               "  u16 m = va_arg(ap, u16);\n  va_end(ap);\n%s\n  return x + n * m;\n}" % body)
    x = (x + 3 * 5) & 0xFFFF
    body, x = steps(N + 1, x)
    out.append("__attribute__((noinline)) u16 f_stk(long long a, long long b, u16 c,\n"
               "    u16 d, u16 e, u16 x) {\n%s\n  return x + (u16)(a - b) + c + d + e;\n}"
               % body)
    x = (x + (9 - 4) + 1 + 2 + 3) & 0xFFFF
    calls = "".join("  x = f%d(x);\n" % i for i in range(N))
    out.append("int main(void) {\n  u16 x = 1;\n%s  x = f_fixed(x);\n"
               "  x = f_pinned(x);\n  x = fp(x);\n  x = f_va(3, x, 5);\n"
               "  x = f_stk(9, 4, 1, 2, 3, x);\n  return x != %du;\n}" % (calls, x))
    return "\n".join(out) + "\n"


def banked(t, rt, work):
    """Build the banked program, place it with r88-bank, link and run it;
    the failures"""
    fails = []
    src = os.path.join(work, "banked.c")
    with open(src, "w") as f:
        f.write(banked_source())
    obj = os.path.join(work, "banked.o")
    rc, _, err = run(t.cc + ["-O2", "-c", "-o", obj, src])
    if rc:
        return ["banked.c compiles: " + first_error(err)]
    elf, r88 = os.path.join(work, "banked.elf"), os.path.join(work, "banked.R88")
    rc, err = t.link(rt, obj, elf)
    if rc:
        return ["the driver links banked.o (with r88-bank): " + err]
    # Where each function went: the output section of its symbol
    rc, out, err = run([t.objdump, "-t", elf])
    if rc:
        return ["objdump reads banked.elf: " + err]
    where = {}
    for line in out.splitlines():
        f = line.split()
        if len(f) >= 5 and " F " in line:
            where[f[-1]] = f[-3]
    pages = {sec for sec in where.values() if re.fullmatch(r"\.bank\d+", sec)}
    if len(pages) < 2:
        fails.append("banked.o is spread over code banks (got %r)" % sorted(pages))
    if where.get("f_pinned") != ".bank20":
        fails.append("f_pinned goes to code bank 20 (got %s)" % where.get("f_pinned"))
    for fn in ("f_fixed", "f_va", "f_stk"):
        if where.get(fn) != ".text":
            fails.append("%s stays in the main bank (got %s)" % (fn, where.get(fn)))
    rc, _, err = run([t.objcopy, "-O", "binary", elf, r88])
    if rc:
        return fails + ["objcopy makes banked.R88: " + err]
    if os.path.getsize(r88) <= 0x10000:
        fails.append("banked.R88 is bigger than 64 KB (%d bytes)" % os.path.getsize(r88))
    rc, out, _ = run([t.emu, "--headless", "--no-save", "--semihost", "--frames",
                      str(FRAMES), r88])
    if rc is None or not out.endswith(EOT):
        fails.append("the banked program exits")
    elif rc:
        fails.append("the banked program exits with 0 (got %d)" % rc)
    return fails


def is_torture(name):
    return name.endswith(".c") and not name.startswith("c/")


def read_list():
    """torture.txt: {test name: [levels]}"""
    tests = {}
    with open(LIST) as f:
        for line in f:
            line = line.split("#")[0].split()
            if line:
                tests[line[0]] = line[1:]
    return tests


def write_list(results):
    passing = {}
    for (name, level), outcome in results.items():
        if outcome == "pass":
            passing.setdefault(name, []).append(level)
    with open(LIST, "w") as f:
        f.write("# GCC torture tests (gcc.c-torture/execute) that pass, and the levels\n"
                "# they pass at. tests/codegen/test_codegen.py checks that they still\n"
                "# do; --survey --update rewrites this list.\n")
        for name in sorted(passing):
            f.write("%s %s\n" % (name, " ".join(l for l in LEVELS if l in passing[name])))


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--llvm", default=os.path.join(WORKSPACE, "r88-build", "llvm"))
    ap.add_argument("--tools", default=os.path.join(WORKSPACE, "r88-build", "binutils"))
    ap.add_argument("--misterocket", default=os.path.join(WORKSPACE, "misterocket"))
    ap.add_argument("--gcc", default=os.path.join(WORKSPACE, "gcc"))
    ap.add_argument("--compiler", choices=["clang", "gcc"], default="clang")
    ap.add_argument("--install", default=os.path.join(WORKSPACE, "r88-build", "install"))
    ap.add_argument("-j", type=int, default=4,
                    help="tests at a time (default 4: each may use up to 2 GB)")
    ap.add_argument("--cflags", default="",
                    help="extra compiler options for every test, e.g. -mstatic-frames")
    ap.add_argument("--survey", action="store_true")
    ap.add_argument("--update", action="store_true")
    ap.add_argument("-v", action="store_true", help="show each failure's reason")
    ap.add_argument("only", nargs="*",
                    help="run just these tests (e.g. pr31448-2.c, or c/'s float.c), at every level")
    args = ap.parse_args()
    t = Tools(args)
    if not os.path.exists(t.emu):
        subprocess.run(["make", "-C", os.path.dirname(t.emu)], check=True, capture_output=True)

    work = tempfile.mkdtemp(prefix="r88codegen-")
    rt, err = t.build_runtime(work)
    if rt is None:
        print("FAIL: the runtime builds:", err)
        return 1

    torture = os.path.join(args.gcc, "gcc", "testsuite", "gcc.c-torture", "execute")
    jobs = []  # (name, level, src, flags)
    own_only = [n for n in args.only if os.path.exists(os.path.join(HERE, "c", n))]
    args.only = [n for n in args.only if n not in own_only]
    for src in sorted(glob.glob(os.path.join(HERE, "c", "*.c"))):
        if (own_only or args.only) and os.path.basename(src) not in own_only:
            continue
        for level in LEVELS:
            jobs.append(("c/" + os.path.basename(src), level, src, []))
    if args.only or own_only:
        wanted = {name: LEVELS for name in args.only}
    elif args.survey:
        wanted = {os.path.basename(s): LEVELS
                  for s in glob.glob(os.path.join(torture, "*.c"))}
    else:
        wanted = read_list()
    if wanted and not os.path.isdir(torture):
        print("FAIL: no torture tests at", torture)
        return 1
    skipped, missing = 0, 0
    for name in sorted(wanted):
        src = os.path.join(torture, name)
        if not os.path.exists(src):
            missing += 1  # newer than this GCC tree
            continue
        applies, extra = directives(src)
        if not applies:
            skipped += 1
            continue
        for level in wanted[name]:
            jobs.append((name, level, src, TORTURE_FLAGS + extra))

    results = {}
    with concurrent.futures.ThreadPoolExecutor(args.j) as pool:
        futures = {pool.submit(t.build_and_run, rt, work, src, level, flags): (name, level)
                   for name, level, src, flags in jobs}
        for f in concurrent.futures.as_completed(futures):
            results[futures[f]] = f.result()

    for what in ([] if args.only or own_only else banked(t, rt, work)):
        results[("banked", what)] = "fail"
    failed = sorted(k for k, v in results.items() if v != "pass")
    own = [k for k in failed if not is_torture(k[0])]
    if args.survey:
        kinds = {}
        for k, v in results.items():
            if is_torture(k[0]):
                kind = v.split(":")[0]
                kinds.setdefault((k[1], kind), 0)
                kinds[(k[1], kind)] += 1
        print("skipped %d torture tests that don't apply" % skipped)
        for level in LEVELS:
            print(level, ", ".join("%s %d" % (kind, n) for (l, kind), n in sorted(kinds.items())
                                   if l == level))
        if args.v:
            for k in failed:
                print("%s %s: %s" % (k[0], k[1], results[k]))
        if args.update:
            write_list({k: v for k, v in results.items() if is_torture(k[0])})
        for k in own:
            print("FAIL: %s %s: %s" % (k[0], k[1], results[k]))
        return 1 if own else 0
    for k in failed:
        print("FAIL: %s %s: %s" % (k[0], k[1], results[k]))
    if missing:
        print("%d listed torture tests aren't in %s" % (missing, torture))
    if skipped and not args.survey:
        print("%d torture tests skipped (they don't apply, or need the C library)" % skipped)
    print("%d passed, %d failed" % (len(results) - len(failed), len(failed)))
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
