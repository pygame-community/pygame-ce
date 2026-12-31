#!/bin/bash
set -e -x

cd $(dirname `readlink -f "$0"`)

# This file installs tools (meson+ninja) needed to build dependencies
# Also installs setuptools to make sure distutils is available (on newer python
# versions) because some builds may need it.

if [ -n "$PG_MOBILE_OS" ]; then
    export PG_PIP_EXTRA_FLAGS=""
elif [[ "$OSTYPE" == "linux-gnu"* ]]; then
    export PG_PIP_EXTRA_FLAGS="--user"
elif [[ "$OSTYPE" == "darwin"* ]]; then
    export PG_PIP_EXTRA_FLAGS="--break-system-packages"
fi

# pin versions for stability (remember to keep updated)
python3 -m pip install $PG_PIP_EXTRA_FLAGS setuptools==83.0.0 meson==1.11.2 ninja==1.13.0

if [[ -z "$PG_MOBILE_OS" && "$OSTYPE" == "linux-gnu"* ]]; then
    cp /root/.local/bin/* /usr/bin
fi
