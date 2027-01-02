#!/bin/bash
set -e -x

cd $(dirname `readlink -f "$0"`)

source ../download.sh

XMP_VERSION=4.7.4
XMP="libxmp-${XMP_VERSION}"


pg_download https://github.com/libxmp/libxmp/releases/download/${XMP}/${XMP}.tar.gz ${XMP}.tar.gz

sha512sum -c libxmp.sha512
tar xzf ${XMP}.tar.gz
cd ${XMP}

if [ -n "$PG_MOBILE_OS" ]; then
    PG_XMP_EXTRA_ARGS="-DBUILD_SHARED=$PG_MOBILE_SHARED -DBUILD_STATIC=$PG_MOBILE_STATIC -DLIBXMP_DOCS=OFF"
fi

cmake . $PG_BASE_CMAKE_FLAGS -DLIBXMP_PIC=1 $PG_XMP_EXTRA_ARGS

make
make install
