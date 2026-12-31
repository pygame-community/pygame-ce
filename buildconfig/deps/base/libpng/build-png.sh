#!/bin/bash
set -e -x

cd $(dirname `readlink -f "$0"`)

source ../download.sh

PNG=libpng-1.6.59

pg_download http://download.sourceforge.net/libpng/${PNG}.tar.gz ${PNG}.tar.gz
sha512sum -c png.sha512

tar xzf ${PNG}.tar.gz
cd $PNG

if [ -n "$PG_MOBILE_OS" ]; then
    PG_PNG_LINK_ARGS="-DPNG_SHARED=$PG_MOBILE_SHARED -DPNG_STATIC=$PG_MOBILE_STATIC"
else
    PG_PNG_LINK_ARGS="-DPNG_STATIC=0"
fi

cmake . $PG_BASE_CMAKE_FLAGS -DPNG_TESTS=0 -DPNG_TOOLS=0 $PG_PNG_LINK_ARGS -DPNG_FRAMEWORK=0
make
make install
