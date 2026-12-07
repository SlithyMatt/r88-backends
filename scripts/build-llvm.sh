#!/bin/sh
# Build the Rocket88 LLVM tools from the llvm-project fork's r88 branch. For
# now (milestone M3a) that is the MC layer: llvm-mc, llvm-objdump and
# llvm-readobj, and what the lit tests need.
#
#   scripts/build-llvm.sh [SOURCE]
#
# SOURCE: the llvm-project checkout (default: ../llvm-project beside this
# repository). The build directory is ../r88-build/llvm, and the tools are
# in its bin directory. Building needs CMake and Ninja.
#
# R88 is an experimental target. LLVM needs at least one ordinary target as
# well, so MSP430, a small one, is built too.
set -e
HERE=$(cd "$(dirname "$0")/.." && pwd)
SRC=$(cd "${1:-$HERE/../llvm-project}" && pwd)
BUILD=$HERE/../r88-build/llvm
mkdir -p "$BUILD"
cd "$BUILD"
if [ ! -f build.ninja ]; then
	cmake -G Ninja "$SRC/llvm" \
		-DCMAKE_BUILD_TYPE=Release -DLLVM_ENABLE_ASSERTIONS=ON \
		-DLLVM_TARGETS_TO_BUILD=MSP430 \
		-DLLVM_EXPERIMENTAL_TARGETS_TO_BUILD=R88 \
		-DLLVM_ENABLE_ZSTD=OFF -DLLVM_ENABLE_ZLIB=OFF -DLLVM_ENABLE_LIBXML2=OFF
fi
ninja llvm-mc llvm-objdump llvm-readobj FileCheck not count
echo "Built in $(pwd)/bin. Lit tests: bin/llvm-lit $SRC/llvm/test/MC/R88 $SRC/llvm/test/MC/Disassembler/R88"
