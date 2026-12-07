#!/bin/sh
# Build the Rocket88 LLVM tools from the llvm-project fork's r88 branch:
# clang and llc (milestone M3b), the MC tools llvm-mc, llvm-objdump and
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
#
# Memory: an LLVM compile job takes 1-3 GB, and linking clang statically
# several more, so the build runs 4 compile jobs (R88_COMPILE_JOBS to
# change it) and 1 link at a time. Ninja's default, one job per core plus
# two, can need far more memory than a 16 GB machine has.
set -e
HERE=$(cd "$(dirname "$0")/.." && pwd)
SRC=$(cd "${1:-$HERE/../llvm-project}" && pwd)
BUILD=$HERE/../r88-build/llvm
mkdir -p "$BUILD"
cd "$BUILD"
if [ ! -f build.ninja ]; then
	cmake -G Ninja "$SRC/llvm" \
		-DCMAKE_BUILD_TYPE=Release -DLLVM_ENABLE_ASSERTIONS=ON \
		-DLLVM_ENABLE_PROJECTS=clang \
		-DLLVM_TARGETS_TO_BUILD=MSP430 \
		-DLLVM_EXPERIMENTAL_TARGETS_TO_BUILD=R88 \
		-DLLVM_ENABLE_ZSTD=OFF -DLLVM_ENABLE_ZLIB=OFF -DLLVM_ENABLE_LIBXML2=OFF \
		-DLLVM_PARALLEL_COMPILE_JOBS=${R88_COMPILE_JOBS:-4} \
		-DLLVM_PARALLEL_LINK_JOBS=1
fi
ninja clang llc llvm-mc llvm-objdump llvm-readobj FileCheck not count
echo "Built in $(pwd)/bin. Lit tests: bin/llvm-lit $SRC/llvm/test/MC/R88 $SRC/llvm/test/MC/Disassembler/R88"
