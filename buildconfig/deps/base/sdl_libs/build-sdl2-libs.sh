#!/bin/bash
set -e -x

cd $(dirname `readlink -f "$0"`)

source ../download.sh

SDL2_VER="2.32.10"
SDL2="SDL2-$SDL2_VER"
IMG2_VER="2.8.13-pgce"
IMG2="SDL_image-$IMG2_VER"
# SDL2_ttf: SDL2 branch, most updated deps (for Windows prebuilts)
# and fixes (reports 2.25.0)
TTF2_VER="f7bde1e428c787287a8e3d9d57af52d2e7b3aadd"
TTF2="SDL_ttf-$TTF2_VER"
# SDL2_mixer: SDL2 branch, most updated deps (for Windows prebuilts)
# and fixes, including the pygame-ce#4028 fix (reports 2.9.0)
MIX2_VER="14c5755bc282d3a4fd1f12d82c59dcb1b441302d"
MIX2="SDL_mixer-$MIX2_VER"


# Download
pg_download https://github.com/libsdl-org/SDL/releases/download/release-$SDL2_VER/$SDL2.tar.gz ${SDL2}.tar.gz
pg_download https://github.com/pygame-community/SDL_image/archive/refs/tags/$IMG2_VER.tar.gz ${IMG2}.tar.gz
pg_download https://github.com/libsdl-org/SDL_mixer/archive/$MIX2_VER.tar.gz ${MIX2}.tar.gz
pg_download https://github.com/libsdl-org/SDL_ttf/archive/$TTF2_VER.tar.gz ${TTF2}.tar.gz
sha512sum -c sdl2.sha512

# On mac/manylinux we have to make use of standard dynamic linking rather than
# dlopen-ing the library itself. This is important for when auditwheel/delocate
# moves libraries into the wheel.
PG_DEPS_SHARED=0

# Build SDL
tar xzf ${SDL2}.tar.gz

# this is for renaming the tip.tar.gz
# mv SDL-* ${SDL2}

PG_SDL_ARGS="-DSDL_VULKAN=0"
if [ -n "$PG_MOBILE_OS" ]; then
    # Mobile builds keep SDL's default platform options, so -DSDL_VULKAN=0
    # isn't applied: the Android/iOS backends are left as SDL configures them.
    PG_SDL_ARGS="-DSDL_SHARED=$PG_MOBILE_SHARED -DSDL_STATIC=$PG_MOBILE_STATIC \
        -DSDL_TEST=OFF -DSDL_TESTS=OFF -DSDL_STATIC_PIC=ON"
elif [[ "$MAC_ARCH" == "arm64" ]]; then
    # Build SDL with ARM optimisations on M1 macs
    export ARM_EXTRA_FLAGS="-DSDL_ARMSIMD=1 -DSDL_ARMNEON=1"
fi

cd $SDL2
mkdir builddir && cd builddir

cmake -S .. -B . $PG_BASE_CMAKE_FLAGS $PG_SDL_ARGS $ARM_EXTRA_FLAGS
make
make install

cd ../..


# Build SDL_image
tar xzf ${IMG2}.tar.gz
cd $IMG2
if [ -n "$PG_MOBILE_OS" ]; then
      export SDL_IMAGE_CONFIGURE="-DSDL2IMAGE_BACKEND_IMAGEIO=OFF -DSDL2IMAGE_SAMPLES=OFF \
            -DSDL2IMAGE_TESTS=OFF -DSDL2IMAGE_STRICT=ON"
elif [[ "$OSTYPE" == "darwin"* ]]; then
      # Mac OSX
      # disable imageio is so it doesn't use the built in mac image loading.
      # Since it is not as compatible with some jpg/png files.
      export SDL_IMAGE_CONFIGURE="-DSDL2IMAGE_BACKEND_IMAGEIO=0"
else
      export SDL_IMAGE_CONFIGURE=
fi

mkdir builddir && cd builddir

# We prefer libpng and libjpeg-turbo over stb-image at the moment
# We also don't compile avif and jxl support at the moment
cmake -S .. -B . $PG_BASE_CMAKE_FLAGS $SDL_IMAGE_CONFIGURE \
      -DSDL2IMAGE_DEPS_SHARED=$PG_DEPS_SHARED -DSDL2IMAGE_VENDORED=0 \
      -DSDL2IMAGE_BACKEND_STB=0 -DSDL2IMAGE_AVIF=0 -DSDL2IMAGE_JXL=0 \
      -DSDL2IMAGE_TIF=1 -DSDL2IMAGE_WEBP=1

make
make install

cd ../..

# Build SDL_ttf
tar xzf ${TTF2}.tar.gz
cd $TTF2
mkdir builddir && cd builddir

# We already build freetype+harfbuzz for pygame.freetype
# So we make SDL_ttf use that instead of SDL_ttf vendored copies
if [ -n "$PG_MOBILE_OS" ]; then
    PG_TTF_EXTRA_ARGS="-DSDL2TTF_SAMPLES=OFF"
fi
cmake -S .. -B . $PG_BASE_CMAKE_FLAGS -DSDL2TTF_VENDORED=0 -DSDL2TTF_HARFBUZZ=1 $PG_TTF_EXTRA_ARGS
make
make install

cd ../..


# Build SDL_mixer
tar xzf ${MIX2}.tar.gz
cd $MIX2
mkdir builddir && cd builddir

if [ -n "$PG_MOBILE_OS" ]; then
    # On mobile, FLAC, MP3 and Ogg Vorbis are decoded with SDL_mixer's
    # vendored dr_flac, minimp3 and stb_vorbis, and MIDI is played with the
    # vendored Timidity; libFLAC, mpg123, libvorbis and fluidsynth aren't built.
    PG_MIXER_CODEC_ARGS="-DSDL2MIXER_SAMPLES=OFF -DSDL2MIXER_CMD=OFF \
        -DSDL2MIXER_FLAC=ON -DSDL2MIXER_FLAC_LIBFLAC=OFF -DSDL2MIXER_FLAC_DRFLAC=ON \
        -DSDL2MIXER_MP3=ON -DSDL2MIXER_MP3_MPG123=OFF -DSDL2MIXER_MP3_MINIMP3=ON -DSDL2MIXER_VORBIS=STB \
        -DSDL2MIXER_OPUS=ON \
        -DSDL2MIXER_MOD=ON -DSDL2MIXER_MOD_XMP=ON -DSDL2MIXER_MOD_MODPLUG=OFF \
        -DSDL2MIXER_WAVPACK=ON -DSDL2MIXER_GME=OFF \
        -DSDL2MIXER_MIDI=ON -DSDL2MIXER_MIDI_TIMIDITY=ON -DSDL2MIXER_MIDI_FLUIDSYNTH=OFF -DSDL2MIXER_MIDI_NATIVE=OFF"
else
    # We prefer libflac, mpg123 and ogg-vorbis over SDL vendored implementations
    # at the moment. This can be changed later if need arises.
    # We don't build with libgme for now
    PG_MIXER_CODEC_ARGS="-DSDL2MIXER_FLAC_LIBFLAC=1 -DSDL2MIXER_FLAC_DRFLAC=0 \
        -DSDL2MIXER_MP3_MPG123=1 -DSDL2MIXER_MP3_MINIMP3=0 \
        -DSDL2MIXER_VORBIS=VORBISFILE"
fi

cmake -S .. -B . $PG_BASE_CMAKE_FLAGS \
      -DSDL2MIXER_DEPS_SHARED=$PG_DEPS_SHARED -DSDL2MIXER_VENDORED=0 \
      $PG_MIXER_CODEC_ARGS

make
make install
