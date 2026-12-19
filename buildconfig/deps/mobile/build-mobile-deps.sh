#!/bin/bash
#
# Cross-compile pygame-ce's native dependencies (SDL2, SDL2_image, SDL2_mixer,
# SDL2_ttf, freetype, harfbuzz and the image/audio codec libraries) for an iOS
# or Android target.
#
# This is run by cibuildwheel as the `before-build` step for iOS and Android
# (see [tool.cibuildwheel.ios] and [tool.cibuildwheel.android] in
# pyproject.toml). The target is taken from CIBUILDWHEEL_BUILD_IDENTIFIER.
#
# Libraries are installed into build/deps/<os>_<arch>/prefix, and
# build/deps/current is pointed at the most recently built target, so that the
# pygame build can find the libraries (via pkg-config) at a fixed location.
#
# * On iOS, all libraries are built as static libraries, because an iOS app
#   can't load arbitrary dylibs; they are linked into a single pygame extension
#   module (see meson.build).
# * On Android, all libraries are built as shared libraries, so that every
#   pygame extension module shares a single copy of SDL. auditwheel vendors
#   them into the wheel.
#
# zlib is provided by the iOS SDK and the Android NDK. MP3, FLAC and Ogg Vorbis
# are decoded by the codecs vendored in SDL2_mixer (minimp3, dr_flac and
# stb_vorbis), so mpg123, libFLAC and libvorbis aren't needed. MIDI is played
# with SDL2_mixer's vendored Timidity; fluidsynth and portmidi aren't built, so
# pygame.midi is not available on mobile.
#
# Library versions match the desktop builds in ../base, and the downloads are
# verified against the checksums in ../base/*/*.sha512.

set -euo pipefail

SDL2_VER=2.32.10
# pygame-community fork of SDL_image
IMG2_VER=2.8.13-pgce
# SDL2_ttf and SDL2_mixer are built from commits on their SDL2 branches
# (reporting 2.25.0 and 2.9.0 respectively); see ../base/sdl_libs.
TTF2_VER=f7bde1e428c787287a8e3d9d57af52d2e7b3aadd
MIX2_VER=14c5755bc282d3a4fd1f12d82c59dcb1b441302d
PNG_VER=1.6.59
JPEG_VER=3.2.1
TIFF_VER=4.7.2
WEBP_VER=1.6.0
FREETYPE_VER=2.15.0
HARFBUZZ_VER=15.1.0
OGG_VER=1.3.6
OPUS_VER=1.6.1
OPUSFILE_VER=0.12
XMP_VER=4.7.4
WAVPACK_VER=5.9.0

# CIBUILDWHEEL_BUILD_IDENTIFIER is {python}-{os}_{arch}, e.g.
# cp313-ios_arm64_iphonesimulator or cp313-android_arm64_v8a.
CIBW_OS_ARCH=${CIBUILDWHEEL_BUILD_IDENTIFIER#*-}
CIBW_OS=${CIBW_OS_ARCH%%_*}
CIBW_ARCH=${CIBW_OS_ARCH#*_}

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
PROJECT_DIR=$(cd "$SCRIPT_DIR/../../.." && pwd)
BASE_DEPS_DIR=$(cd "$SCRIPT_DIR/../base" && pwd)
BUILD_DEPS=$PROJECT_DIR/build/deps
DOWNLOADS=$BUILD_DEPS/downloads
WORKDIR=$BUILD_DEPS/$CIBW_OS_ARCH
PREFIX=$WORKDIR/prefix

mkdir -p "$DOWNLOADS" "$WORKDIR/src"
ln -sfn "$CIBW_OS_ARCH" "$BUILD_DEPS/current"

# Build tools (cmake, ninja, pkg-config) must run on the build machine, so they
# are installed with the cross-venv customization disabled; otherwise pip would
# look for iOS or Android wheels. They are installed into the build venv, which
# is on the PATH for the rest of the build (including the pygame build itself,
# which needs ninja and pkg-config). Each Python version gets a fresh build
# venv, so this is done even if the dependencies have already been built.
SITE_PACKAGES=$(python3 -c 'import sys; print(next(p for p in sys.path if p.endswith("site-packages")))')
CROSS_PTH=$SITE_PACKAGES/_cross_venv.pth
[ -e "$CROSS_PTH" ] && mv "$CROSS_PTH" "$CROSS_PTH.disabled"
python3 -m pip install "cmake>=3.24,<5" ninja pkgconf
[ -e "$CROSS_PTH.disabled" ] && mv "$CROSS_PTH.disabled" "$CROSS_PTH"

# before-build runs once per Python version, but the dependencies only need to
# be built once per target.
STAMP=$WORKDIR/deps-$(cat "${BASH_SOURCE[0]}" | shasum -a 256 | cut -c1-16).stamp
if [ -e "$STAMP" ]; then
    echo "pygame-ce dependencies already built for $CIBW_OS_ARCH"
    exit 0
fi
rm -rf "$PREFIX" "$WORKDIR/src" "$WORKDIR"/*.stamp
mkdir -p "$PREFIX" "$WORKDIR/src"

NPROC=$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 4)
TOOLCHAIN=$WORKDIR/toolchain.cmake

case "$CIBW_OS" in
    ios)
        SHARED=OFF
        PLAT=${CIBW_ARCH%_*}        # arm64 | x86_64
        IOS_SDK=${CIBW_ARCH##*_}    # iphoneos | iphonesimulator
        if [ "$PLAT" = "arm64" ]; then GNU_ARCH=aarch64; else GNU_ARCH=x86_64; fi
        IOS_SDK_PATH=$(xcrun --sdk "$IOS_SDK" --show-sdk-path)
        IOS_HOST_TRIPLE=$PLAT-apple-ios$IPHONEOS_DEPLOYMENT_TARGET
        if [ "$IOS_SDK" = "iphonesimulator" ]; then
            IOS_HOST_TRIPLE=$IOS_HOST_TRIPLE-simulator
        fi

        export CC=$(xcrun --find --sdk "$IOS_SDK" clang)
        export CXX=$(xcrun --find --sdk "$IOS_SDK" clang++)
        export AR=$(xcrun --find --sdk "$IOS_SDK" ar)
        export RANLIB=$(xcrun --find --sdk "$IOS_SDK" ranlib)
        export STRIP=$(xcrun --find --sdk "$IOS_SDK" strip)
        export CFLAGS="-target $IOS_HOST_TRIPLE -isysroot $IOS_SDK_PATH -O2 -fPIC"
        export CXXFLAGS="$CFLAGS"
        export LDFLAGS="-target $IOS_HOST_TRIPLE -isysroot $IOS_SDK_PATH"
        # autotools doesn't know about *-apple-ios-simulator; the -target in
        # CFLAGS selects the simulator.
        HOST_TRIPLET=$GNU_ARCH-apple-ios
        BUILD_TRIPLET=$(uname -m | sed 's/arm64/aarch64/')-apple-darwin

        cat > "$TOOLCHAIN" <<EOF
set(CMAKE_SYSTEM_NAME iOS)
set(CMAKE_SYSTEM_PROCESSOR $GNU_ARCH)
set(CMAKE_OSX_ARCHITECTURES $PLAT)
set(CMAKE_OSX_SYSROOT $IOS_SDK_PATH)
set(CMAKE_OSX_DEPLOYMENT_TARGET $IPHONEOS_DEPLOYMENT_TARGET)
set(CMAKE_C_COMPILER $CC)
set(CMAKE_CXX_COMPILER $CXX)
set(CMAKE_C_COMPILER_TARGET $IOS_HOST_TRIPLE)
set(CMAKE_CXX_COMPILER_TARGET $IOS_HOST_TRIPLE)
set(CMAKE_MACOSX_BUNDLE OFF)
set(CMAKE_TRY_COMPILE_TARGET_TYPE STATIC_LIBRARY)
set(CMAKE_FIND_ROOT_PATH "$PREFIX" "$IOS_SDK_PATH")
set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY)
EOF
        # The iOS toolchain sets the flags; don't apply them twice.
        unset IPHONEOS_DEPLOYMENT_TARGET
        ;;
    android)
        SHARED=ON
        # cibuildwheel has already set CC, CXX, CFLAGS, LDFLAGS and
        # CMAKE_TOOLCHAIN_FILE for the target.
        case "$CIBW_ARCH" in
            arm64_v8a) HOST_TRIPLET=aarch64-linux-android ;;
            x86_64) HOST_TRIPLET=x86_64-linux-android ;;
            *) echo "Unsupported Android arch: $CIBW_ARCH"; exit 1 ;;
        esac
        BUILD_TRIPLET=
        # CC is <ndk>/toolchains/llvm/prebuilt/<host>/bin/<triplet><api>-clang
        NDK_TOOLCHAIN=$(cd "$(dirname "$CC")/.." && pwd)
        ANDROID_NDK_ROOT=$(cd "$NDK_TOOLCHAIN/../../../.." && pwd)
        NDK_SYSROOT=$NDK_TOOLCHAIN/sysroot

        # cibuildwheel's toolchain file restricts library and header lookups
        # to the Python prefix; also allow the NDK sysroot (for zlib etc.) and
        # the dependency prefix.
        cat > "$TOOLCHAIN" <<EOF
include($CMAKE_TOOLCHAIN_FILE)
# SDL needs the NDK location to find cpufeatures.
set(ANDROID_NDK "$ANDROID_NDK_ROOT")
list(APPEND CMAKE_FIND_ROOT_PATH "$PREFIX" "$NDK_SYSROOT")
set(CMAKE_LIBRARY_ARCHITECTURE $HOST_TRIPLET)
list(APPEND CMAKE_SYSTEM_LIBRARY_PATH "/usr/lib/$HOST_TRIPLET/$ANDROID_API_LEVEL" "/usr/lib/$HOST_TRIPLET")
EOF
        ;;
    *)
        echo "Unsupported platform: $CIBW_OS"
        exit 1
        ;;
esac
unset LIBRARY_PATH

export PKG_CONFIG=$(command -v pkgconf)
export PKG_CONFIG_LIBDIR=$PREFIX/lib/pkgconfig
export PKG_CONFIG_PATH=$PREFIX/lib/pkgconfig
unset PKG_CONFIG_RELOCATE_PATHS
# cibuildwheels' Android backend sets CMAKE_TOOLCHAIN_FILE; this
# build file requires some additions. To avoid confusion over which
# file is in effect (confusion which causes errors in CMake 4.5.*),
# ensure the environment variable has been cleared.
unset CMAKE_TOOLCHAIN_FILE

CMAKE_FLAGS=(
    -G Ninja
    -DCMAKE_TOOLCHAIN_FILE="$TOOLCHAIN"
    -DCMAKE_BUILD_TYPE=Release
    -DCMAKE_INSTALL_PREFIX="$PREFIX"
    -DCMAKE_INSTALL_LIBDIR=lib
    -DCMAKE_PREFIX_PATH="$PREFIX"
    -DCMAKE_POSITION_INDEPENDENT_CODE=ON
    -DBUILD_SHARED_LIBS=$SHARED
    -DBUILD_TESTING=OFF
    -DCMAKE_INTERPROCEDURAL_OPTIMIZATION=OFF
    -DCMAKE_POLICY_VERSION_MINIMUM=3.5
)

# Download a source archive and verify it against the desktop checksums.
fetch() {
    local url=$1
    local name=${2:-$(basename "$url")}
    local archive=$DOWNLOADS/$name
    if [ ! -e "$archive" ]; then
        curl --fail --location --silent --show-error --retry 5 -o "$archive.tmp" "$url"
        mv "$archive.tmp" "$archive"
    fi
    local expected
    expected=$(cat "$BASE_DEPS_DIR"/*/*.sha512 | awk -v n="$name" '$2 == n { print $1 }')
    if [ -z "$expected" ]; then
        echo "No checksum for $name in $BASE_DEPS_DIR"
        exit 1
    fi
    echo "$expected  $archive" | shasum -a 512 -c -
    tar -xf "$archive" -C "$WORKDIR/src"
}

# Configure, build and install a CMake project.
cmake_build() {
    local src=$1
    shift
    cmake -S "$src" -B "$src/_build" "${CMAKE_FLAGS[@]}" "$@"
    cmake --build "$src/_build" --parallel "$NPROC"
    cmake --install "$src/_build"
}

begin() { echo "::group::$1"; }
end() { echo "::endgroup::"; }

SRC=$WORKDIR/src

# zlib is provided by the iOS SDK and the Android NDK, but neither ships a
# pkg-config file for it. Several of the libraries below declare a pkg-config
# dependency on zlib, so provide one.
mkdir -p "$PREFIX/lib/pkgconfig"
cat > "$PREFIX/lib/pkgconfig/zlib.pc" <<EOF
Name: zlib
Description: zlib compression library (provided by the platform SDK)
Version: 1.2.13
Libs: -lz
Cflags:
EOF

begin "libpng $PNG_VER"
fetch "https://download.sourceforge.net/libpng/libpng-$PNG_VER.tar.gz"
cmake_build "$SRC/libpng-$PNG_VER" \
    -DPNG_SHARED=$SHARED -DPNG_STATIC=$([ $SHARED = ON ] && echo OFF || echo ON) \
    -DPNG_TESTS=OFF -DPNG_TOOLS=OFF -DPNG_FRAMEWORK=OFF
end

begin "libjpeg-turbo $JPEG_VER"
fetch "https://github.com/libjpeg-turbo/libjpeg-turbo/releases/download/$JPEG_VER/libjpeg-turbo-$JPEG_VER.tar.gz"
# SIMD needs nasm on x86_64, and its objects are rejected when linking for the
# iOS simulator; the C code paths are used on x86_64 instead.
JPEG_SIMD=ON
[ "$CIBW_ARCH" = "x86_64" ] || [ "$CIBW_ARCH" = "x86_64_iphonesimulator" ] && JPEG_SIMD=OFF
cmake_build "$SRC/libjpeg-turbo-$JPEG_VER" \
    -DENABLE_SHARED=$SHARED -DENABLE_STATIC=$([ $SHARED = ON ] && echo OFF || echo ON) \
    -DWITH_TURBOJPEG=OFF -DWITH_TOOLS=OFF -DWITH_TESTS=OFF -DWITH_SIMD=$JPEG_SIMD
end

begin "libtiff $TIFF_VER"
fetch "https://download.osgeo.org/libtiff/tiff-$TIFF_VER.tar.gz"
cmake_build "$SRC/tiff-$TIFF_VER" \
    -Dtiff-tools=OFF -Dtiff-tests=OFF -Dtiff-contrib=OFF -Dtiff-docs=OFF \
    -Dlzma=OFF -Dwebp=OFF -Dzstd=OFF -Dlerc=OFF -Djbig=OFF -Dlibdeflate=OFF \
    -Dtiff-cxx=OFF -Dtiff-framework=OFF
end

begin "libwebp $WEBP_VER"
fetch "https://storage.googleapis.com/downloads.webmproject.org/releases/webp/libwebp-$WEBP_VER.tar.gz"
cmake_build "$SRC/libwebp-$WEBP_VER" \
    -DWEBP_BUILD_ANIM_UTILS=OFF -DWEBP_BUILD_CWEBP=OFF -DWEBP_BUILD_DWEBP=OFF \
    -DWEBP_BUILD_GIF2WEBP=OFF -DWEBP_BUILD_IMG2WEBP=OFF -DWEBP_BUILD_VWEBP=OFF \
    -DWEBP_BUILD_WEBPINFO=OFF -DWEBP_BUILD_WEBPMUX=OFF -DWEBP_BUILD_EXTRAS=OFF
end

begin "freetype $FREETYPE_VER"
fetch "https://download.savannah.gnu.org/releases/freetype/freetype-$FREETYPE_VER.tar.gz"
# freetype is built without harfbuzz (harfbuzz depends on freetype, and is
# only used directly by SDL2_ttf). Apple's HVF library is in the iOS SDK, but
# freetype doesn't add it to freetype2.pc, so the static library can't be
# linked; HVF support is disabled.
cmake_build "$SRC/freetype-$FREETYPE_VER" \
    -DFT_DISABLE_HARFBUZZ=ON -DFT_DISABLE_BZIP2=ON -DFT_DISABLE_BROTLI=ON \
    -DFT_DISABLE_HVF=ON \
    -DFT_REQUIRE_PNG=ON -DFT_REQUIRE_ZLIB=ON
end

begin "harfbuzz $HARFBUZZ_VER"
fetch "https://github.com/harfbuzz/harfbuzz/releases/download/$HARFBUZZ_VER/harfbuzz-$HARFBUZZ_VER.tar.xz"
cmake_build "$SRC/harfbuzz-$HARFBUZZ_VER" \
    -DHB_HAVE_FREETYPE=ON -DHB_HAVE_CORETEXT=OFF -DHB_HAVE_GLIB=OFF -DHB_HAVE_ICU=OFF \
    -DHB_BUILD_UTILS=OFF -DHB_BUILD_SUBSET=OFF -DHB_BUILD_RASTER=OFF \
    -DHB_BUILD_VECTOR=OFF -DHB_BUILD_GPU=OFF
end

begin "libogg $OGG_VER"
fetch "https://downloads.xiph.org/releases/ogg/libogg-$OGG_VER.tar.gz"
cmake_build "$SRC/libogg-$OGG_VER" -DINSTALL_DOCS=OFF
end

begin "opus $OPUS_VER"
fetch "https://downloads.xiph.org/releases/opus/opus-$OPUS_VER.tar.gz"
cmake_build "$SRC/opus-$OPUS_VER" \
    -DOPUS_BUILD_SHARED_LIBRARY=$SHARED -DOPUS_BUILD_PROGRAMS=OFF \
    -DOPUS_BUILD_TESTING=OFF
end

begin "opusfile $OPUSFILE_VER"
fetch "https://downloads.xiph.org/releases/opus/opusfile-$OPUSFILE_VER.tar.gz"
# opusfile only has an autotools build.
pushd "$SRC/opusfile-$OPUSFILE_VER"
./configure \
    --host="$HOST_TRIPLET" ${BUILD_TRIPLET:+--build="$BUILD_TRIPLET"} \
    --prefix="$PREFIX" --libdir="$PREFIX/lib" \
    $([ $SHARED = ON ] && echo "--enable-shared --disable-static" || echo "--disable-shared --enable-static") \
    --with-pic --disable-http --disable-examples --disable-doc
make -j "$NPROC" install
popd
end

begin "libxmp $XMP_VER"
fetch "https://github.com/libxmp/libxmp/releases/download/libxmp-$XMP_VER/libxmp-$XMP_VER.tar.gz"
cmake_build "$SRC/libxmp-$XMP_VER" \
    -DBUILD_SHARED=$SHARED -DBUILD_STATIC=$([ $SHARED = ON ] && echo OFF || echo ON) \
    -DLIBXMP_PIC=ON -DLIBXMP_DOCS=OFF
end

begin "wavpack $WAVPACK_VER"
fetch "https://github.com/dbry/WavPack/releases/download/$WAVPACK_VER/wavpack-$WAVPACK_VER.tar.xz"
cmake_build "$SRC/wavpack-$WAVPACK_VER" \
    -DWAVPACK_BUILD_PROGRAMS=OFF -DWAVPACK_INSTALL_DOCS=OFF \
    -DWAVPACK_INSTALL_CMAKE_MODULE=ON -DWAVPACK_INSTALL_PKGCONFIG_MODULE=ON \
    -DWAVPACK_ENABLE_ASM=OFF
end

begin "SDL2 $SDL2_VER"
fetch "https://github.com/libsdl-org/SDL/releases/download/release-$SDL2_VER/SDL2-$SDL2_VER.tar.gz"
cmake_build "$SRC/SDL2-$SDL2_VER" \
    -DSDL_SHARED=$SHARED -DSDL_STATIC=$([ $SHARED = ON ] && echo OFF || echo ON) \
    -DSDL_TEST=OFF -DSDL_TESTS=OFF -DSDL_STATIC_PIC=ON
end

begin "SDL2_image $IMG2_VER"
fetch "https://github.com/pygame-community/SDL_image/archive/refs/tags/$IMG2_VER.tar.gz" "SDL_image-$IMG2_VER.tar.gz"
cmake_build "$SRC/SDL_image-$IMG2_VER" \
    -DSDL2IMAGE_VENDORED=OFF -DSDL2IMAGE_DEPS_SHARED=OFF -DSDL2IMAGE_SAMPLES=OFF \
    -DSDL2IMAGE_TESTS=OFF -DSDL2IMAGE_BACKEND_STB=OFF -DSDL2IMAGE_BACKEND_IMAGEIO=OFF \
    -DSDL2IMAGE_AVIF=OFF -DSDL2IMAGE_JXL=OFF -DSDL2IMAGE_TIF=ON -DSDL2IMAGE_WEBP=ON \
    -DSDL2IMAGE_STRICT=ON
end

begin "SDL2_ttf $TTF2_VER"
fetch "https://github.com/libsdl-org/SDL_ttf/archive/$TTF2_VER.tar.gz" "SDL_ttf-$TTF2_VER.tar.gz"
cmake_build "$SRC/SDL_ttf-$TTF2_VER" \
    -DSDL2TTF_VENDORED=OFF -DSDL2TTF_HARFBUZZ=ON -DSDL2TTF_SAMPLES=OFF
end

begin "SDL2_mixer $MIX2_VER"
fetch "https://github.com/libsdl-org/SDL_mixer/archive/$MIX2_VER.tar.gz" "SDL_mixer-$MIX2_VER.tar.gz"
cmake_build "$SRC/SDL_mixer-$MIX2_VER" \
    -DSDL2MIXER_VENDORED=OFF -DSDL2MIXER_DEPS_SHARED=OFF -DSDL2MIXER_SAMPLES=OFF \
    -DSDL2MIXER_CMD=OFF \
    -DSDL2MIXER_FLAC=ON -DSDL2MIXER_FLAC_DRFLAC=ON -DSDL2MIXER_FLAC_LIBFLAC=OFF \
    -DSDL2MIXER_MP3=ON -DSDL2MIXER_MP3_MINIMP3=ON -DSDL2MIXER_MP3_MPG123=OFF \
    -DSDL2MIXER_VORBIS=STB \
    -DSDL2MIXER_OPUS=ON \
    -DSDL2MIXER_MOD=ON -DSDL2MIXER_MOD_XMP=ON -DSDL2MIXER_MOD_MODPLUG=OFF \
    -DSDL2MIXER_WAVPACK=ON \
    -DSDL2MIXER_GME=OFF \
    -DSDL2MIXER_MIDI=ON -DSDL2MIXER_MIDI_TIMIDITY=ON \
    -DSDL2MIXER_MIDI_FLUIDSYNTH=OFF -DSDL2MIXER_MIDI_NATIVE=OFF
end

if [ "$CIBW_OS" = "ios" ]; then
    # Make sure nothing dynamic can be picked up by the linker.
    find "$PREFIX" \( -name '*.dylib' -o -name '*.so' -o -name '*.so.*' \) -delete
fi

touch "$STAMP"
