#!/bin/sh
# Build the exact autoconf and automake that binutils (and GCC) regenerate
# their configure scripts and Makefile.in files with, into a private prefix.
# Only needed by whoever changes a configure.ac or Makefile.am in a fork.
#
#   scripts/setup-autotools.sh [PREFIX]     (default: ~/.local/r88-autotools)
#   export PATH=PREFIX/bin:$PATH
set -e
PREFIX=${1:-$HOME/.local/r88-autotools}
AUTOCONF=autoconf-2.69
AUTOMAKE=automake-1.15.1
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
cd "$WORK"
for t in autoconf/$AUTOCONF automake/$AUTOMAKE; do
	curl -fsSL "https://ftp.gnu.org/gnu/$t.tar.gz" | tar xz
done
(cd $AUTOCONF && ./configure --prefix="$PREFIX" >/dev/null && make >/dev/null && make install >/dev/null)
PATH=$PREFIX/bin:$PATH
(cd $AUTOMAKE && ./configure --prefix="$PREFIX" >/dev/null && make >/dev/null && make install >/dev/null)
"$PREFIX/bin/autoconf" --version | head -1
"$PREFIX/bin/automake" --version | head -1
