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

# Dispatch to the shell wget fixture without starting external commands.
timeout() {
    [[ "$1" == -k && "$2" == 5s && "$3" == 30m && "$4" == wget ]]
    shift 3
    "$@"
}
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

# Model the runner's ncurses installation without requiring it on the host.
for edition in desktop server; do (
    source "$edition/scripts/functions.sh"
    source "$edition/scripts/02-base-system.sh"
    ROOTFS="$scratch/$edition/x86_64/rootfs"
    host="$scratch/$edition/host"
    target="$ROOTFS/usr/lib/pkgconfig"
    mkdir -p "$host" "$target"
    cat > "$host/tinfo.pc" <<'PC'
Name: tinfo
Description: host-only test package
Version: 1
Libs: -ltinfo
PC
    sed 's/tinfo/target-test/g; s|-ltarget-test|-L/usr/test/lib -ltarget-test|' \
        "$host/tinfo.pc" > "$target/target-test.pc"
    export PKG_CONFIG_PATH="$host"
    pkg-config --exists tinfo
    (
        target_packages
        if pkg-config --exists tinfo; then exit 1; fi
        flags=$(pkg-config --libs target-test)
        [[ "$flags" == *"-L$ROOTFS/usr/test/lib"* ]]
    )
    [[ "$PKG_CONFIG_PATH" == "$host" ]]
    sed -n '/^#!\/bin\/sh$/,/^EOF$/{ /^EOF$/!p; }' "$edition/scripts/08-initramfs-iso.sh" > "$scratch/init"
    test -s "$scratch/init"
    sh -n "$scratch/init"
    echo "PASS $edition cross dependencies and early init"
); done

# Exercise the real CI dispatcher without running the compiler or using sudo.
for EDITION in server desktop server-core; do (
    export EDITION ARCH=x86_64 STAGE=system JENTECK_BUILD_ROOT="$scratch"
    unset JENTECK_SERVER_CORE
    bash() {
        [[ "$1" == "${EDITION%-core}/build.sh" && "$2" == "$ARCH" ]]
        [[ "$START_PHASE:$END_PHASE" == 4:7 ]]
        if [[ "$EDITION" == server-core ]]; then
            [[ "$JENTECK_SERVER_CORE" == 1 ]]
        else
            [[ -z "${JENTECK_SERVER_CORE:-}" ]]
        fi
    }
    source ci/cloud-stage.sh > /dev/null
    echo "PASS $EDITION system dispatch"
); done

# Run the Base recipe offline. Capture the actual configure arguments so
# options accidentally attached to another package cannot pass this test.
for edition in desktop server; do (
    source "$edition/scripts/functions.sh"
    source "$edition/scripts/versions.sh"
    source "$edition/scripts/02-base-system.sh"
    ARCH=x86_64 JOBS=1
    BUILD_DIR="$scratch/$edition/stage"
    ROOTFS="$BUILD_DIR/rootfs"
    ISO_STAGING="$BUILD_DIR/iso"
    OUTPUT="$BUILD_DIR/output"
    prepare_dirs
    mkdir -p "$ROOTFS/usr/include" "$BUILD_DIR/toolchain/bin"
    touch "$ROOTFS/usr/include/byteswap.h"
    gcc="$BUILD_DIR/toolchain/bin/$ARCH-jenteck-linux-gnu-gcc"
    cat > "$gcc" <<'GCC'
#!/bin/bash
if [[ $1 == -print-file-name=* ]]; then
    echo "${0%/*}/${1#*=}"
fi
GCC
    chmod +x "$gcc"
    touch "$BUILD_DIR/toolchain/bin/"{libgcc_s.so.1,libstdc++.so.6}
    fetch() { :; }
    xtract() {
        local dir="$BUILD_DIR/work/${1%.tar.*}"
        mkdir -p "$dir"
        touch "$dir/.config"
        printf '%s\n' '#!/bin/bash' 'printf "%s\\n" "$@" > args' > "$dir/configure"
        chmod +x "$dir/configure"
    }
    make() {
        if [[ "${PWD##*/}" == util-linux-* && "${!#}" == install ]]; then
            [[ "$1" == "DESTDIR=$ROOTFS" ]]
            touch staged
        fi
    }
    build_base_system
    util="$BUILD_DIR/work/util-linux-$UTIL_LINUX_VER"
    test -f "$util/staged"
    for option in --disable-makeinstall-chown --disable-makeinstall-setuid \
        --bindir=/usr/bin --sbindir=/usr/sbin --libdir=/usr/lib \
        --without-tinfo --without-ncursesw --without-ncurses; do
        grep -Fxq -- "$option" "$util/args" || die "Missing util-linux option $option"
    done
    echo "PASS $edition unprivileged util-linux staging"
); done

# Reject successful HTTP responses containing the wrong content, including
# a previously cached error page. Only the verified archive may be extracted.
for edition in desktop server; do (
    source "$edition/scripts/functions.sh"
    source "$edition/scripts/versions.sh"
    BUILD_DIR="$scratch/$edition/zlib"
    mkdir -p "$BUILD_DIR"/{sources,work} "$BUILD_DIR/zlib-$ZLIB_VER"
    echo verified > "$BUILD_DIR/zlib-$ZLIB_VER/configure"
    tar -cJf "$BUILD_DIR/good.tar.xz" -C "$BUILD_DIR" "zlib-$ZLIB_VER"
    digest=$(sha256sum < "$BUILD_DIR/good.tar.xz")
    digest=${digest%% *}
    name="zlib-$ZLIB_VER.tar.xz"
    url="https://example.invalid/$name"
    archive="$BUILD_DIR/sources/$name"
    wget() { echo '<html>Unavailable</html>' > "$4"; }
    if (fetch "$url" "$digest") >"$scratch/log" 2>&1; then
        die "Accepted invalid zlib download"
    fi
    [[ ! -e "$archive" ]]
    if compgen -G "$archive.part.*" >/dev/null; then exit 1; fi
    echo corrupt > "$archive"
    wget() { cp "$BUILD_DIR/good.tar.xz" "$4"; }
    fetch "$url" "$digest"
    wget() { return 1; }
    fetch "$url" "$digest"
    xtract "$name"
    grep -qx verified "$BUILD_DIR/work/zlib-$ZLIB_VER/configure"
    echo "PASS $edition verified archive recovery"
); done

for edition in desktop server; do (
    source "$edition/scripts/functions.sh"
    source "$edition/scripts/versions.sh"
    BUILD_DIR="$scratch/$edition/dbus"
    mkdir -p "$BUILD_DIR/sources"
    name="dbus-$DBUS_VER.tar.xz"
    digest=$(printf verified | sha256sum)
    primary="https://example.invalid/$name"
    mirror="https://mirror.invalid/dbus_$DBUS_VER.orig.tar.xz"
    timeout() {
        [[ "$1" == -k && "$2" == 5s && "$3" == 90s && "$4" == wget ]] || exit 1
        [[ "$*" == *"--timeout=20 --tries=2"* ]] || exit 1
        echo "${!#}" >> "$BUILD_DIR/attempts"
        if [[ "${!#}" == "$primary" ]]; then return 124; fi
        printf '%s' "$response" > "$8"
    }
    response=corrupt
    if (fetch "$primary" "${digest%% *}" "$mirror") > "$scratch/log" 2>&1; then exit 1; fi
    [[ -z "$(ls -A "$BUILD_DIR/sources")" ]]
    response=verified
    : > "$BUILD_DIR/attempts"
    fetch "$primary" "${digest%% *}" "$mirror"
    diff -u <(printf '%s\n' "$primary" "$mirror") "$BUILD_DIR/attempts"
    grep -qx verified "$BUILD_DIR/sources/$name"
    echo "PASS $edition D-Bus timeout, checksum and mirror fallback"
); done
