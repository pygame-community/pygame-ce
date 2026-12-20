# Shared configuration for building pygame-ce's native dependencies for iOS
# and Android.
#
# This file is sourced by build_ios_deps.sh and build_android_deps.sh, which
# cibuildwheel runs as the `before-build` step (see [tool.cibuildwheel.ios] and
# [tool.cibuildwheel.android] in pyproject.toml). The entry script must export
# PG_MOBILE_OS (ios or android) before sourcing this file.
#
# The libraries are built by the same scripts in ../base that are used for the
# desktop builds; this file and the entry scripts only set up the
# cross-compilation environment (in the same way that ../mac/build_mac_deps.sh
# does for macOS). The base scripts check PG_MOBILE_OS for mobile-specific
# options.
#
# Libraries are installed into build/deps/<os>_<arch>/prefix, and
# build/deps/current is pointed at the most recently built target, so that the
# pygame build can find the libraries (via pkg-config) at a fixed location.
#
# zlib is provided by the iOS SDK and the Android NDK. MP3, FLAC and Ogg Vorbis
# are decoded by the codecs vendored in SDL2_mixer (minimp3, dr_flac and
# stb_vorbis), so mpg123, libFLAC and libvorbis aren't needed. MIDI is played
# with SDL2_mixer's vendored Timidity; fluidsynth and portmidi aren't built, so
# pygame.midi is not available on mobile.
#
# The build machine must provide pkgconf and unxz (e.g. `brew install pkgconf
# xz` on macOS).

# CIBUILDWHEEL_BUILD_IDENTIFIER is {python}-{os}_{arch}, e.g.
# cp314-ios_arm64_iphonesimulator or cp314-android_arm64_v8a.
CIBW_OS_ARCH=${CIBUILDWHEEL_BUILD_IDENTIFIER#*-}
CIBW_OS=${CIBW_OS_ARCH%%_*}
if [ "$CIBW_OS" != "$PG_MOBILE_OS" ]; then
    echo "$(basename "$0") can't build for $CIBUILDWHEEL_BUILD_IDENTIFIER" >&2
    exit 1
fi
export PG_MOBILE_OS
export PG_MOBILE_ARCH=${CIBW_OS_ARCH#*_}

MOBILE_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
DEPS_DIR=$(cd "$MOBILE_DIR/.." && pwd)
BASE_DEPS_DIR=$DEPS_DIR/base
PROJECT_DIR=$(cd "$DEPS_DIR/../.." && pwd)
BUILD_DEPS=$PROJECT_DIR/build/deps
WORKDIR=$BUILD_DEPS/$CIBW_OS_ARCH
export PG_DEP_PREFIX=$WORKDIR/prefix

# Source archives are downloaded once and shared by all targets. If a cached
# archive is corrupt, the build fails its checksum check; delete the archive
# from this directory to download it again.
export PG_DOWNLOAD_DIR=$PROJECT_DIR/.downloads

mkdir -p "$WORKDIR" "$PG_DOWNLOAD_DIR"
ln -sfn "$CIBW_OS_ARCH" "$BUILD_DEPS/current"

# The libraries to build, in dependency order (paths relative to ../base).
PG_MOBILE_LIBS=(
    libpng/build-png.sh
    libjpegturbo/build-jpeg-turbo.sh
    libtiff/build-tiff.sh
    libwebp/build-webp.sh
    freetype/build-freetype.sh   # freetype and harfbuzz
    libxmp/build-libxmp.sh
    ogg/build-ogg.sh
    opus/build-opus.sh           # opus and opusfile
    wavpack/build-wavpack.sh
    sdl_libs/build-sdl2-libs.sh  # SDL2, SDL2_image, SDL2_ttf, SDL2_mixer
)

# Use the build machine's pkgconf. The PyPI pkgconf wheel (which cibuildwheel
# installs into the Android build venv) is skipped, because its wrapper adds
# the .pc files of the Python environment to the search path. The wheel's
# commands are Python scripts, which start with "#!".
pg_find_host_pkgconf() {
    local candidate
    for candidate in $(type -ap pkgconf); do
        if [ "$(head -c 2 "$candidate")" != "#!" ]; then
            echo "$candidate"
            return 0
        fi
    done
    return 1
}
if ! PKG_CONFIG=$(pg_find_host_pkgconf); then
    echo "pkgconf was not found on the PATH; install it (e.g. 'brew install pkgconf')." >&2
    exit 1
fi
echo "Using pkg-config: $PKG_CONFIG"
export PKG_CONFIG
export PKG_CONFIG_PATH=$PG_DEP_PREFIX/lib/pkgconfig
export PKG_CONFIG_LIBDIR=$PG_DEP_PREFIX/lib/pkgconfig
unset PKG_CONFIG_RELOCATE_PATHS

NPROC=$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 4)
export MAKEFLAGS="-j$NPROC"

# cibuildwheel's cross-venv customization (_cross_venv.pth) makes Python in
# the build venv report the target platform. Build tools (pip, meson) must see
# the build machine, so the customization is disabled while the dependencies
# are built, and restored on exit (including on failure).
SITE_PACKAGES=$(python3 -c 'import sys; print(next(p for p in sys.path if p.endswith("site-packages")))')
CROSS_PTH=$SITE_PACKAGES/_cross_venv.pth
pg_restore_cross_venv() {
    if [ -e "$CROSS_PTH.disabled" ]; then
        mv "$CROSS_PTH.disabled" "$CROSS_PTH"
    fi
}
trap pg_restore_cross_venv EXIT
if [ -e "$CROSS_PTH" ]; then
    mv "$CROSS_PTH" "$CROSS_PTH.disabled"
fi

# Build tools are installed into the build venv, which is on the PATH for the
# rest of the build (including the pygame build itself, which needs ninja).
# Each Python version gets a fresh build venv, so this is done even if the
# dependencies have already been built.
bash "$BASE_DEPS_DIR/buildtools/install.sh"

# before-build runs once per Python version, but the dependencies only need to
# be built once per target. The stamp changes whenever any of the scripts used
# to build them changes, or the target's deployment settings change (only one
# of IPHONEOS_DEPLOYMENT_TARGET and ANDROID_API_LEVEL is set for each platform).
pg_mobile_stamp() {
    local dirs=(mobile base/download.sh base/buildtools)
    local script
    for script in "${PG_MOBILE_LIBS[@]}"; do
        dirs+=("base/$(dirname "$script")")
    done
    (
        cd "$DEPS_DIR"
        find "${dirs[@]}" -type f | LC_ALL=C sort | xargs shasum -a 256
        echo "IPHONEOS_DEPLOYMENT_TARGET=${IPHONEOS_DEPLOYMENT_TARGET:-}"
        echo "ANDROID_API_LEVEL=${ANDROID_API_LEVEL:-}"
    ) | shasum -a 256 | cut -c1-16
}
STAMP=$WORKDIR/deps-$(pg_mobile_stamp).stamp
if [ -e "$STAMP" ]; then
    echo "pygame-ce dependencies already built for $CIBW_OS_ARCH"
    exit 0
fi

# Write a meson cross file for the target to $PG_MESON_CROSS_FILE. The
# compiler and linker flags are taken from CFLAGS, CXXFLAGS and LDFLAGS.
pg_write_meson_cross_file() {
    cat > "$PG_MESON_CROSS_FILE" <<EOF
[binaries]
c = '$CC'
cpp = '$CXX'
ar = '$AR'
strip = '$STRIP'
pkg-config = '$PKG_CONFIG'

[host_machine]
system = '$PG_MESON_SYSTEM'
subsystem = '$PG_MESON_SUBSYSTEM'
kernel = '$PG_MESON_KERNEL'
cpu_family = '$PG_MESON_CPU_FAMILY'
cpu = '$PG_MESON_CPU'
endian = 'little'

[properties]
needs_exe_wrapper = true
pkg_config_libdir = ['$PG_DEP_PREFIX/lib/pkgconfig']
EOF
}

# Export the PG_BASE_*_FLAGS used by the base scripts.
pg_mobile_base_flags() {
    local default_library autotools_libs
    if [ "$PG_MOBILE_SHARED" = ON ]; then
        default_library=shared
        autotools_libs="--enable-shared --disable-static"
    else
        default_library=static
        autotools_libs="--disable-shared --enable-static"
    fi

    export PG_BASE_CMAKE_FLAGS="-DCMAKE_TOOLCHAIN_FILE=$PG_CMAKE_TOOLCHAIN \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_INSTALL_PREFIX=$PG_DEP_PREFIX \
        -DCMAKE_INSTALL_LIBDIR=lib \
        -DCMAKE_PREFIX_PATH=$PG_DEP_PREFIX \
        -DCMAKE_POSITION_INDEPENDENT_CODE=ON \
        -DBUILD_SHARED_LIBS=$PG_MOBILE_SHARED \
        -DBUILD_TESTING=OFF \
        -DCMAKE_INTERPROCEDURAL_OPTIMIZATION=OFF \
        -DCMAKE_POLICY_VERSION_MINIMUM=3.5"

    export PG_BASE_CONFIGURE_FLAGS="--host=$PG_HOST_TRIPLET \
        ${PG_BUILD_TRIPLET:+--build=$PG_BUILD_TRIPLET} \
        --prefix=$PG_DEP_PREFIX --libdir=$PG_DEP_PREFIX/lib \
        --with-pic $autotools_libs"

    export PG_BASE_MESON_FLAGS="--prefix=$PG_DEP_PREFIX \
        -Dlibdir=lib \
        -Dbuildtype=release \
        -Ddefault_library=$default_library \
        --wrap-mode=nodownload \
        --cross-file=$PG_MESON_CROSS_FILE"
}

# Build all the libraries into a clean prefix. The base scripts download and
# build in their own directory, so they are run from a per-target copy of
# ../base; this keeps targets from interfering with each other, and keeps the
# source tree clean.
pg_mobile_run_builds() {
    rm -rf "$PG_DEP_PREFIX" "$WORKDIR/base" "$WORKDIR/src" "$WORKDIR"/deps-*.stamp
    mkdir -p "$PG_DEP_PREFIX/lib/pkgconfig"

    # zlib is provided by the iOS SDK and the Android NDK, but neither ships a
    # pkg-config file for it. Several libraries declare a pkg-config
    # dependency on zlib, so provide one. None of them checks the zlib
    # version, so the Version field is left empty; it can't be omitted,
    # because pkgconf ignores a .pc file without one.
    cat > "$PG_DEP_PREFIX/lib/pkgconfig/zlib.pc" <<EOF
Name: zlib
Description: zlib compression library (provided by the platform SDK)
Version:
Libs: -lz
Cflags:
EOF

    cp -R "$BASE_DEPS_DIR" "$WORKDIR/base"
    local script
    for script in "${PG_MOBILE_LIBS[@]}"; do
        echo "::group::$script"
        bash "$WORKDIR/base/$script"
        echo "::endgroup::"
    done
}

pg_mobile_finish() {
    # The per-target copy of ../base holds the extracted sources and build
    # trees, which aren't needed once the libraries are installed.
    rm -rf "$WORKDIR/base"
    touch "$STAMP"
}
