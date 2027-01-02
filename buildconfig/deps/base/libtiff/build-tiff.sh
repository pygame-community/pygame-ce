#!/bin/bash
set -e -x

cd $(dirname `readlink -f "$0"`)

source ../download.sh

TIFF=tiff-4.7.2

pg_download https://download.osgeo.org/libtiff/${TIFF}.tar.gz ${TIFF}.tar.gz
sha512sum -c tiff.sha512

tar xzf ${TIFF}.tar.gz
cd $TIFF

if [ -n "$PG_MOBILE_OS" ]; then
    # Only the platform zlib (and libjpeg) are available on mobile.
    PG_TIFF_EXTRA_ARGS="-Dlerc=OFF -Djbig=OFF -Dlibdeflate=OFF -Dtiff-cxx=OFF -Dtiff-framework=OFF"
fi

# turn off lzma, webp and zstd so that cmake does not try to pick them up from
# the system.
cmake . $PG_BASE_CMAKE_FLAGS -Dlzma=OFF -Dwebp=OFF -Dzstd=OFF \
    -Dtiff-tools=OFF -Dtiff-tests=OFF -Dtiff-contrib=OFF -Dtiff-docs=OFF $PG_TIFF_EXTRA_ARGS

make
make install
