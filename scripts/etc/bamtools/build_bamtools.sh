#!/usr/bin/env bash
# Builds bamtools (the API library, static and shared, and the bamtools command line tool) without cmake,
# installing the same layout as its cmake install: lib/bamtools, include/bamtools/{api,shared}, bin/bamtools
# usage, from the top of a bamtools checkout:
#   build_bamtools.sh CXX NUM_CORES INSTALL_DIR [extra compile/link flags, e.g. zlib -I/-L] [jsoncpp install dir]
# the command line tool uses the jsoncpp in src/third_party/jsoncpp if the checkout has one, otherwise the jsoncpp install dir
set -euo pipefail
CXX="$1"
NUM_CORES="$2"
INSTALL_DIR="$3"
EXTRA_FLAGS="${4:-}"
JSONCPP_DIR="${5:-}"

# version from CMakeLists.txt, either project( BamTools VERSION x.y.z ) or set( BamTools_VERSION_MAJOR x ) etc.
VERSION=$(sed -n 's/^project( *BamTools *VERSION *\([0-9.]*\).*/\1/p' CMakeLists.txt)
if [ -z "$VERSION" ]; then
  VERSION=$(for p in MAJOR MINOR BUILD; do sed -n "s/^set( *BamTools_VERSION_$p *\([0-9]*\) *)/\1/p" CMakeLists.txt; done | paste -sd. -)
fi
IFS=. read -r VERSION_MAJOR VERSION_MINOR VERSION_BUILD <<< "$VERSION"
CXXFLAGS="-std=c++11 -O3 -DNDEBUG -Wall -D_FILE_OFFSET_BITS=64 -fPIC -Isrc $EXTRA_FLAGS"

compile() { # compile OBJDIR FLAGS FILES...
  export CXX OBJ_DIR="$1" COMPILE_FLAGS="$CXXFLAGS $2"
  shift 2
  mkdir -p "$OBJ_DIR"
  printf '%s\n' "$@" | xargs -P "$NUM_CORES" -n 1 sh -c \
    '$CXX $COMPILE_FLAGS -c "$1" -o "$OBJ_DIR/$(echo "$1" | tr / _ | sed "s/\.cpp\$/.o/")"' _
}

# API library
apiSources=$(find src/api -name '*.cpp' ! -name '*_win_p.cpp' | sort)
compile build/api "-DBAMTOOLS_API_LIBRARY" $apiSources
mkdir -p build/lib
rm -f build/lib/libbamtools.a
ar rcs build/lib/libbamtools.a build/api/*.o
if [ "$(uname -s)" = Darwin ]; then
  $CXX -dynamiclib -o build/lib/libbamtools.$VERSION.dylib -install_name "$INSTALL_DIR/lib/bamtools/libbamtools.$VERSION.dylib" \
    -compatibility_version $VERSION -current_version $VERSION build/api/*.o $EXTRA_FLAGS -lz
  SHARED=libbamtools.$VERSION.dylib
  SHARED_LINK=libbamtools.dylib
else
  $CXX -shared -o build/lib/libbamtools.so.$VERSION -Wl,-soname,libbamtools.so.$VERSION build/api/*.o $EXTRA_FLAGS -lz
  SHARED=libbamtools.so.$VERSION
  SHARED_LINK=libbamtools.so
fi

# bamtools command line tool, linked against the static library
mkdir -p build/generated
printf '#ifndef BAMTOOLS_VERSION_H\n#define BAMTOOLS_VERSION_H\n#define BAMTOOLS_VERSION_MAJOR %s\n#define BAMTOOLS_VERSION_MINOR %s\n#define BAMTOOLS_VERSION_BUILD %s\n#endif\n' \
  $VERSION_MAJOR $VERSION_MINOR $VERSION_BUILD > build/generated/bamtools_version.h
if [ -d src/third_party/jsoncpp ]; then
  compile build/jsoncpp "-DBAMTOOLS_JSONCPP_LIBRARY" src/third_party/jsoncpp/*.cpp
  TOOLKIT_FLAGS="-Isrc/third_party"
  JSONCPP_LIBS="build/jsoncpp/*.o"
else
  if [ -z "$JSONCPP_DIR" ] || [ ! -f "$JSONCPP_DIR/include/json/json.h" ]; then
    echo "bamtools has no bundled jsoncpp, give the jsoncpp install directory as the fifth argument" >&2
    exit 1
  fi
  # compiled as C++17 to match the C++17 jsoncpp build from setup.py, linked against its static library
  TOOLKIT_FLAGS="-std=c++17 -I$JSONCPP_DIR/include"
  JSONCPP_LIBS="$JSONCPP_DIR/lib/libjsoncpp.a"
fi
compile build/utils "-DBAMTOOLS_UTILS_LIBRARY -Isrc/api $TOOLKIT_FLAGS" src/utils/*.cpp
compile build/toolkit "-Ibuild/generated -Isrc/api -Isrc/utils $TOOLKIT_FLAGS" src/toolkit/*.cpp
$CXX -o build/bamtools build/toolkit/*.o build/utils/*.o $JSONCPP_LIBS build/lib/libbamtools.a $EXTRA_FLAGS -lz

# install
mkdir -p "$INSTALL_DIR/lib/bamtools" "$INSTALL_DIR/include/bamtools/api/algorithms" "$INSTALL_DIR/include/bamtools/shared" "$INSTALL_DIR/bin"
cp build/lib/libbamtools.a "build/lib/$SHARED" "$INSTALL_DIR/lib/bamtools/"
ln -sf "$SHARED" "$INSTALL_DIR/lib/bamtools/$SHARED_LINK"
cp src/api/*.h "$INSTALL_DIR/include/bamtools/api/"
cp src/api/algorithms/*.h "$INSTALL_DIR/include/bamtools/api/algorithms/"
cp src/shared/bamtools_global.h "$INSTALL_DIR/include/bamtools/shared/"
cp build/bamtools "$INSTALL_DIR/bin/bamtools-$VERSION"
ln -sf "bamtools-$VERSION" "$INSTALL_DIR/bin/bamtools"
