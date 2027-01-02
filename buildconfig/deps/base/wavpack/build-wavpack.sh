#!/bin/bash
set -e -x

cd $(dirname `readlink -f "$0"`)

source ../download.sh

WAVPACK_VERSION=5.9.0
WAVPACK="wavpack-${WAVPACK_VERSION}"

pg_download https://github.com/dbry/WavPack/releases/download/${WAVPACK_VERSION}/${WAVPACK}.tar.xz ${WAVPACK}.tar.xz

sha512sum -c wavpack.sha512
tar xf ${WAVPACK}.tar.xz
cd ${WAVPACK}

if [ -n "$PG_MOBILE_OS" ]; then
    PG_WAVPACK_EXTRA_ARGS="-DWAVPACK_BUILD_PROGRAMS=OFF -DWAVPACK_INSTALL_DOCS=OFF \
        -DWAVPACK_INSTALL_CMAKE_MODULE=ON -DWAVPACK_INSTALL_PKGCONFIG_MODULE=ON \
        -DWAVPACK_ENABLE_ASM=OFF"
fi

cmake . $PG_BASE_CMAKE_FLAGS $PG_WAVPACK_EXTRA_ARGS

make
make install
