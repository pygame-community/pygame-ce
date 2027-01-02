#!/bin/bash
set -e -x

cd $(dirname `readlink -f "$0"`)

source ../download.sh

OPUS=opus-1.6.1
OPUS_FILE=opusfile-0.12

pg_download http://downloads.xiph.org/releases/opus/${OPUS}.tar.gz ${OPUS}.tar.gz
pg_download http://downloads.xiph.org/releases/opus/${OPUS_FILE}.tar.gz ${OPUS_FILE}.tar.gz
sha512sum -c opus.sha512

tar xzf ${OPUS}.tar.gz
cd $OPUS

if [ -n "$PG_MOBILE_OS" ]; then
    PG_EXTRA_OPUS_ARGS="--disable-doc --disable-extra-programs"
    PG_EXTRA_OPUSFILE_ARGS="--disable-examples --disable-doc"
fi

# Opus doesn't support rtcd on ARM Windows yet.
if [ "$WIN_ARCH" == "aarch64" ]; then
  PG_EXTRA_OPUS_ARGS="--disable-rtcd"
fi

./configure $PG_BASE_CONFIGURE_FLAGS $PG_EXTRA_OPUS_ARGS
make
make install

cd ..

tar xzf ${OPUS_FILE}.tar.gz
cd $OPUS_FILE

./configure $PG_BASE_CONFIGURE_FLAGS --disable-http $PG_EXTRA_OPUSFILE_ARGS
make
make install
