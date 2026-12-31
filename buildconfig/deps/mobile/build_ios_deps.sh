#!/bin/bash
#
# Cross-compile pygame-ce's native dependencies for an iOS target.
#
# This is run by cibuildwheel as the `before-build` step for iOS (see
# [tool.cibuildwheel.ios] in pyproject.toml); the target is taken from
# CIBUILDWHEEL_BUILD_IDENTIFIER. See config_mobile.sh for details.
#
# All libraries are built as static libraries, because an iOS app can't load
# arbitrary dylibs; they are linked into a single pygame extension module (see
# meson.build).

set -euo pipefail

export PG_MOBILE_OS=ios
source "$(dirname "${BASH_SOURCE[0]}")/config_mobile.sh"

export PG_MOBILE_SHARED=OFF
export PG_MOBILE_STATIC=ON

# PG_MOBILE_ARCH is <arch>_<sdk>, e.g. arm64_iphoneos or x86_64_iphonesimulator.
IOS_ARCH=${PG_MOBILE_ARCH%_*}
IOS_SDK=${PG_MOBILE_ARCH##*_}
case "$IOS_ARCH" in
    arm64) GNU_ARCH=aarch64 ;;
    x86_64) GNU_ARCH=x86_64 ;;
    *) echo "Unsupported iOS arch: $IOS_ARCH" >&2; exit 1 ;;
esac
IOS_SDK_PATH=$(xcrun --sdk "$IOS_SDK" --show-sdk-path)
IOS_HOST_TRIPLE=$IOS_ARCH-apple-ios$IPHONEOS_DEPLOYMENT_TARGET
if [ "$IOS_SDK" = "iphonesimulator" ]; then
    IOS_HOST_TRIPLE=$IOS_HOST_TRIPLE-simulator
    PG_MESON_SUBSYSTEM=ios-simulator
else
    PG_MESON_SUBSYSTEM=ios
fi

# Assigned before exporting, so that an xcrun failure stops the build.
CC=$(xcrun --find --sdk "$IOS_SDK" clang)
CXX=$(xcrun --find --sdk "$IOS_SDK" clang++)
AR=$(xcrun --find --sdk "$IOS_SDK" ar)
RANLIB=$(xcrun --find --sdk "$IOS_SDK" ranlib)
STRIP=$(xcrun --find --sdk "$IOS_SDK" strip)
export CC CXX AR RANLIB STRIP
export CFLAGS="-target $IOS_HOST_TRIPLE -isysroot $IOS_SDK_PATH -O2 -fPIC"
export CXXFLAGS="$CFLAGS"
export LDFLAGS="-target $IOS_HOST_TRIPLE -isysroot $IOS_SDK_PATH"

# autotools doesn't know about *-apple-ios-simulator; the -target in CFLAGS
# selects the simulator.
PG_HOST_TRIPLET=$GNU_ARCH-apple-ios
PG_BUILD_TRIPLET=$(uname -m | sed 's/arm64/aarch64/')-apple-darwin

PG_CMAKE_TOOLCHAIN=$WORKDIR/toolchain.cmake
cat > "$PG_CMAKE_TOOLCHAIN" <<EOF
set(CMAKE_SYSTEM_NAME iOS)
set(CMAKE_SYSTEM_PROCESSOR $GNU_ARCH)
set(CMAKE_OSX_ARCHITECTURES $IOS_ARCH)
set(CMAKE_OSX_SYSROOT $IOS_SDK_PATH)
set(CMAKE_OSX_DEPLOYMENT_TARGET $IPHONEOS_DEPLOYMENT_TARGET)
set(CMAKE_C_COMPILER $CC)
set(CMAKE_CXX_COMPILER $CXX)
set(CMAKE_C_COMPILER_TARGET $IOS_HOST_TRIPLE)
set(CMAKE_CXX_COMPILER_TARGET $IOS_HOST_TRIPLE)
set(CMAKE_MACOSX_BUNDLE OFF)
set(CMAKE_TRY_COMPILE_TARGET_TYPE STATIC_LIBRARY)
set(CMAKE_FIND_ROOT_PATH "$PG_DEP_PREFIX" "$IOS_SDK_PATH")
set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY)
EOF

PG_MESON_CROSS_FILE=$WORKDIR/meson-cross.ini
PG_MESON_SYSTEM=ios
PG_MESON_KERNEL=xnu
PG_MESON_CPU=$IOS_ARCH
PG_MESON_CPU_FAMILY=$GNU_ARCH
pg_write_meson_cross_file

# The toolchain files set the deployment target; don't apply it twice.
unset IPHONEOS_DEPLOYMENT_TARGET
unset LIBRARY_PATH

pg_mobile_base_flags
pg_mobile_run_builds

# Make sure nothing dynamic can be picked up by the linker.
find "$PG_DEP_PREFIX" \( -name '*.dylib' -o -name '*.so' -o -name '*.so.*' \) -delete

pg_mobile_finish
