#!/bin/bash
set -e -x

cd $(dirname `readlink -f "$0"`)

source ../download.sh

FREETYPE="freetype-2.15.0"
HARFBUZZ_VER=15.1.0
HARFBUZZ_NAME="harfbuzz-$HARFBUZZ_VER"

pg_download https://download.savannah.gnu.org/releases/freetype/${FREETYPE}.tar.gz ${FREETYPE}.tar.gz

pg_download https://github.com/harfbuzz/harfbuzz/releases/download/${HARFBUZZ_VER}/${HARFBUZZ_NAME}.tar.xz ${HARFBUZZ_NAME}.tar.xz
sha512sum -c freetype.sha512

# extract installed sources
tar xzf ${FREETYPE}.tar.gz
unxz ${HARFBUZZ_NAME}.tar.xz
tar xf ${HARFBUZZ_NAME}.tar

cd $FREETYPE

PG_FT_BROTLI="-Dbrotli=enabled"
PG_FT_HB="-Dharfbuzz=dynamic"
PG_FT_EXTRA=""

if [ -n "$PG_MOBILE_OS" ]; then
    # brotli and bzip2 aren't built for mobile. freetype is built without
    # harfbuzz (harfbuzz depends on freetype, and is only used directly by
    # SDL2_ttf). Apple's HVF library is in the iOS SDK, but freetype doesn't
    # add it to freetype2.pc, so a static freetype couldn't be linked.
    PG_FT_BROTLI="-Dbrotli=disabled"
    PG_FT_HB="-Dharfbuzz=disabled"
    PG_FT_BZ2="-Dbzip2=disabled"
    PG_FT_EXTRA="-Dhvf=disabled"
# For now bzip2 is only used on macOS, on other platforms there are issues with
# it.
elif [[ "$OSTYPE" == "darwin"* ]]; then
    export PG_FT_BZ2="-Dbzip2=enabled"
else
    export PG_FT_BZ2="-Dbzip2=disabled"
fi

meson setup _build $PG_BASE_MESON_FLAGS $PG_FT_BROTLI $PG_FT_HB \
    -Dpng=enabled -Dzlib=system $PG_FT_BZ2 $PG_FT_EXTRA

meson compile -C _build
meson install -C _build

cd ..

cd ${HARFBUZZ_NAME}

# harfbuzz has a load of optional dependencies but only freetype is important
# to us.
# Cairo and chafa are only needed for harfbuzz commandline utilities so we
# don't use it. glib available is a bit old so we don't prefer it as of now.
# we also don't compile-in icu so that harfbuzz uses built-in unicode handling
if [ -n "$PG_MOBILE_OS" ]; then
    # Only the shaping library is needed on mobile.
    PG_HB_EXTRA_ARGS="-Dcoretext=disabled -Dutilities=disabled -Dsubset=disabled \
        -Draster=disabled -Dvector=disabled -Dgpu=disabled"
fi

meson setup _build $PG_BASE_MESON_FLAGS -Dfreetype=enabled \
    -Dglib=disabled -Dgobject=disabled -Dcairo=disabled -Dchafa=disabled -Dicu=disabled \
    -Dtests=disabled -Dintrospection=disabled -Ddocs=disabled $PG_HB_EXTRA_ARGS

meson compile -C _build
meson install -C _build

cd ..
