#!/usr/bin/env bash
# Build the separate GPL H.264/AAC tool and ship its full corresponding source.
set -euo pipefail

platform=${1:?Use windows, macos or linux}
destination=${2:?Give an absolute destination directory}
case "$destination" in /*) ;; *) exit 2 ;; esac
recipe="$(cd "$(dirname "$0")" && pwd)/build-ffmpeg.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
cd "$work"
ffmpeg_version=7.1.5
ffmpeg_archive="ffmpeg-$ffmpeg_version.tar.xz"
x264_commit=31e19f92f00c7003fa115047ce50978bc98c3a0d
curl -fsSL --retry 3 "https://ffmpeg.org/releases/$ffmpeg_archive" -o "$ffmpeg_archive"
echo "de668509caf9e35e3cd162473441fdb29538c6d96ed080292b3cf9e6fc5d558f  $ffmpeg_archive" | shasum -a 256 -c -
git init -q x264
git -C x264 fetch --depth 1 https://github.com/mirror/x264.git "$x264_commit"
test "$(git -C x264 rev-parse FETCH_HEAD)" = "$x264_commit"
git -C x264 archive --prefix=x264/ --format=tar.gz FETCH_HEAD > "x264-$x264_commit.tar.gz"

build() {
    local arch=$1
    local build_dir="$work/$arch"
    local prefix="$build_dir/prefix"
    local cross=""
    local cflags=""
    local executable=ffmpeg
    local x264_target=()
    local ffmpeg_target=()
    case "$platform" in
        windows)
            cross=x86_64-w64-mingw32-
            x264_target=(--host=x86_64-w64-mingw32 --cross-prefix="$cross")
            ffmpeg_target=(--arch=x86_64 --target-os=mingw32 --enable-cross-compile --cross-prefix="$cross" --enable-mediafoundation)
            executable=ffmpeg.exe
            ;;
        macos)
            local host="$arch"
            local minimum=10.13
            if [[ "$arch" = arm64 ]]; then
                host=aarch64
                minimum=11.0
            fi
            cflags="-arch $arch -mmacosx-version-min=$minimum"
            x264_target=(--host="$host-apple-darwin")
            ffmpeg_target=(--arch="$host" --target-os=darwin --enable-cross-compile --enable-videotoolbox)
            ;;
        linux) ;;
    esac
    mkdir -p "$build_dir"
    cd "$build_dir"
    source_tree="$build_dir"
    tar -xf "$work/x264-$x264_commit.tar.gz"
    tar -xf "$work/$ffmpeg_archive"
    (
        cd x264
        ./configure "${x264_target[@]}" --prefix="$prefix" --enable-static --disable-cli --disable-opencl \
          --extra-cflags="$cflags" --extra-ldflags="$cflags"
        make -j"${VELO_FFMPEG_JOBS:-4}"
        make install
    )
    (
        cd "ffmpeg-$ffmpeg_version"
        PKG_CONFIG_LIBDIR="$prefix/lib/pkgconfig" ./configure "${ffmpeg_target[@]}" \
          --pkg-config=pkg-config --pkg-config-flags=--static --extra-cflags="$cflags" --extra-ldflags="$cflags" \
          --disable-autodetect --enable-gpl --enable-libx264 --enable-static --disable-shared \
          --disable-doc --disable-debug --disable-ffplay --disable-ffprobe
        make -j"${VELO_FFMPEG_JOBS:-4}" "$executable"
        cp "$executable" "$build_dir/$executable"
    )
}

mkdir -p "$destination/source"
case "$platform" in
    windows)
        build x86_64
        cp "$work/x86_64/ffmpeg.exe" "$destination/"
        ;;
    macos)
        build arm64
        build x86_64
        lipo -create "$work/arm64/ffmpeg" "$work/x86_64/ffmpeg" -output "$destination/ffmpeg"
        codesign --force --sign - "$destination/ffmpeg"
        ;;
    linux)
        build native
        cp "$work/native/ffmpeg" "$destination/"
        ;;
    *) exit 2 ;;
esac
cp "$work/$ffmpeg_archive" "$work/x264-$x264_commit.tar.gz" "$recipe" "$destination/source/"
cp "$source_tree/ffmpeg-$ffmpeg_version/COPYING.GPLv2" "$destination/FFmpeg-COPYING.GPLv2"
cp "$source_tree/ffmpeg-$ffmpeg_version/COPYING.LGPLv2.1" "$destination/FFmpeg-COPYING.LGPLv2.1"
cp "$source_tree/x264/COPYING" "$destination/x264-COPYING"
