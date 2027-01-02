#!/bin/bash
#
# Cross-compile pygame-ce's native dependencies for an Android target.
#
# This is run by cibuildwheel as the `before-build` step for Android (see
# [tool.cibuildwheel.android] in pyproject.toml); the target is taken from
# CIBUILDWHEEL_BUILD_IDENTIFIER. See config_mobile.sh for details.
#
# All libraries are built as shared libraries, so that every pygame extension
# module shares a single copy of SDL. auditwheel vendors them into the wheel.

set -euo pipefail

export PG_MOBILE_OS=android
source "$(dirname "${BASH_SOURCE[0]}")/config_mobile.sh"

export PG_MOBILE_SHARED=ON
export PG_MOBILE_STATIC=OFF

case "$PG_MOBILE_ARCH" in
    arm64_v8a) PG_HOST_TRIPLET=aarch64-linux-android; PG_MESON_CPU_FAMILY=aarch64 ;;
    x86_64) PG_HOST_TRIPLET=x86_64-linux-android; PG_MESON_CPU_FAMILY=x86_64 ;;
    *) echo "Unsupported Android arch: $PG_MOBILE_ARCH" >&2; exit 1 ;;
esac
PG_BUILD_TRIPLET=

# cibuildwheel has already set CC, CXX, AR, STRIP, CFLAGS, LDFLAGS and
# CMAKE_TOOLCHAIN_FILE for the target.
# CC is <ndk>/toolchains/llvm/prebuilt/<host>/bin/<triplet><api>-clang
NDK_TOOLCHAIN=$(cd "$(dirname "$CC")/.." && pwd)
ANDROID_NDK_ROOT=$(cd "$NDK_TOOLCHAIN/../../../.." && pwd)
NDK_SYSROOT=$NDK_TOOLCHAIN/sysroot

# cibuildwheel's toolchain file restricts library and header lookups to the
# Python prefix; also allow the NDK sysroot (for zlib etc.) and the dependency
# prefix.
PG_CMAKE_TOOLCHAIN=$WORKDIR/toolchain.cmake
cat > "$PG_CMAKE_TOOLCHAIN" <<EOF
include($CMAKE_TOOLCHAIN_FILE)
# SDL needs the NDK location to find cpufeatures.
set(ANDROID_NDK "$ANDROID_NDK_ROOT")
list(APPEND CMAKE_FIND_ROOT_PATH "$PG_DEP_PREFIX" "$NDK_SYSROOT")
set(CMAKE_LIBRARY_ARCHITECTURE $PG_HOST_TRIPLET)
list(APPEND CMAKE_SYSTEM_LIBRARY_PATH "/usr/lib/$PG_HOST_TRIPLET/$ANDROID_API_LEVEL" "/usr/lib/$PG_HOST_TRIPLET")
EOF
# Only the wrapper toolchain above may be in effect (having both causes errors
# in some CMake versions), so clear the environment variable.
unset CMAKE_TOOLCHAIN_FILE

PG_MESON_CROSS_FILE=$WORKDIR/meson-cross.ini
PG_MESON_SYSTEM=android
PG_MESON_SUBSYSTEM=android
PG_MESON_KERNEL=linux
PG_MESON_CPU=$PG_MESON_CPU_FAMILY
pg_write_meson_cross_file

unset LIBRARY_PATH

pg_mobile_base_flags
pg_mobile_run_builds
pg_mobile_finish
