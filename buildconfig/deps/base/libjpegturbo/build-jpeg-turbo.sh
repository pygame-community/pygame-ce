#!/bin/bash
set -e -x

cd $(dirname `readlink -f "$0"`)

source ../download.sh

JPEG_VERSION=3.2.1
JPEG="libjpeg-turbo-${JPEG_VERSION}"

pg_download https://github.com/libjpeg-turbo/libjpeg-turbo/releases/download/${JPEG_VERSION}/${JPEG}.tar.gz ${JPEG}.tar.gz

sha512sum -c libjpegturbo.sha512
tar xzf ${JPEG}.tar.gz
cd ${JPEG}

if [ -n "$PG_MOBILE_OS" ]; then
    # SIMD needs nasm on x86_64, and its objects are rejected when linking for
    # the iOS simulator; use the C code paths on x86_64 instead.
    case "$PG_MOBILE_ARCH" in
        x86_64*) PG_JPEG_SIMD=OFF ;;
        *) PG_JPEG_SIMD=ON ;;
    esac
    PG_JPEG_EXTRA_ARGS="-DENABLE_SHARED=$PG_MOBILE_SHARED -DENABLE_STATIC=$PG_MOBILE_STATIC \
        -DWITH_TOOLS=OFF -DWITH_TESTS=OFF -DWITH_SIMD=$PG_JPEG_SIMD"
fi

cmake . $PG_BASE_CMAKE_FLAGS -DWITH_TURBOJPEG=0 $PG_JPEG_EXTRA_ARGS

make
make install
