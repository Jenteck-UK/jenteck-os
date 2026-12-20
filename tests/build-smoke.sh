#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
scratch=$(mktemp -d)
trap 'rm -rf -- "$scratch"' EXIT
for edition in desktop server; do
    SCRIPT_DIR="$PWD/$edition"
    source "$SCRIPT_DIR/scripts/functions.sh"
    source "$SCRIPT_DIR/scripts/02-base-system.sh"
    source "$SCRIPT_DIR/scripts/06-jenfetch-config.sh"
    for ARCH in x86_64 i686; do
        BUILD_DIR="$scratch/$edition/$ARCH"
        ROOTFS="$BUILD_DIR/rootfs"
        ISO_STAGING="$BUILD_DIR/iso"
        OUTPUT="$BUILD_DIR/output"
        prepare_dirs
        if (build_base_system) >"$scratch/log" 2>&1; then exit 1; fi
        grep -q 'Run Phase 1' "$scratch/log"
        mkdir -p "$BUILD_DIR/toolchain/bin"
        ln -s /bin/false "$BUILD_DIR/toolchain/bin/$ARCH-jenteck-linux-gnu-gcc"
        if (build_base_system) >"$scratch/log" 2>&1; then exit 1; fi
        grep -q 'byteswap.h' "$scratch/log"
        echo test > "$ROOTFS/lib/test.so"
        merge_usr
        merge_usr
        [[ -f "$ROOTFS/usr/lib/test.so" && -L "$ROOTFS/bin" ]]
        if [[ "$ARCH" == x86_64 ]]; then [[ -L "$ROOTFS/lib64" ]]; fi
        echo busybox > "$ROOTFS/bin/busybox"
        ln -s ../bin/busybox "$ROOTFS/sbin/init"
        install_jenteck_config
        grep -qx busybox "$ROOTFS/bin/busybox"
        [[ ! -L "$ROOTFS/sbin/init" && -x "$ROOTFS/sbin/init" ]]
        bash -n "$ROOTFS/sbin/init"
        bash -n "$ROOTFS/etc/profile"
        echo "PASS $edition $ARCH"
    done
done

for edition in desktop server; do
    source "$edition/scripts/functions.sh"
    BUILD_DIR="$scratch/$edition/download"
    mkdir -p "$BUILD_DIR/sources"
    url=https://example.invalid/package.tar
    archive="$BUILD_DIR/sources/package.tar"
    wget() { echo incomplete > "$4"; return 1; }
    if (fetch "$url") >"$scratch/log" 2>&1; then exit 1; fi
    [[ ! -e "$archive" ]]
    : > "$archive"
    wget() { echo complete > "$4"; }
    fetch "$url"
    grep -qx complete "$archive"
    wget() { return 1; }
    fetch "$url"
    echo "PASS $edition download retry"
done
