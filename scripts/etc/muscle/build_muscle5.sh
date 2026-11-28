#!/usr/bin/env bash
# Builds MUSCLE 5 (https://github.com/rcedgar/muscle) from the source files listed in src/muscle.vcxproj, with OpenMP
# usage, from the top of a muscle checkout: build_muscle5.sh CXX NUM_CORES INSTALL_DIR
set -euo pipefail
CXX="$1"
NUM_CORES="$2"
INSTALL_DIR="$3"

cd src

# write gitver.txt, the version string compiled into muscle, falling back to "0"
bash gitver.bash > /dev/null 2>&1 || true
[ -s gitver.txt ] || echo '"0"' > gitver.txt

OMP_CFLAGS="-fopenmp"
OMP_LIBS="-fopenmp"
if [ "$(uname -s)" = Darwin ] && $CXX --version 2>&1 | grep -qi clang; then
  # Apple clang uses Homebrew's libomp for OpenMP
  OMP_PREFIX="$(brew --prefix libomp 2>/dev/null || true)"
  if [ -z "$OMP_PREFIX" ] || [ ! -f "$OMP_PREFIX/include/omp.h" ]; then
    echo "muscle 5 needs OpenMP: install it with 'brew install libomp', or build with gcc (-CC gcc-NN -CXX g++-NN)" >&2
    exit 1
  fi
  OMP_CFLAGS="-Xpreprocessor -fopenmp -I$OMP_PREFIX/include"
  OMP_LIBS="-L$OMP_PREFIX/lib -lomp"
fi

mkdir -p objs
export CXX OMP_CFLAGS
sed -n 's/.*ClCompile Include="\([^"]*\)".*/\1/p' muscle.vcxproj |
  xargs -P "$NUM_CORES" -n 1 sh -c '$CXX -O3 -DNDEBUG $OMP_CFLAGS -c "$1" -o "objs/$(basename "$1" .cpp).o"' _
$CXX -O3 objs/*.o -o muscle $OMP_LIBS -lpthread

mkdir -p "$INSTALL_DIR/bin"
cp muscle "$INSTALL_DIR/bin/"
