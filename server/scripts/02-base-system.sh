#!/usr/bin/env bash
# =============================================================================
#  Phase 2 — Base System
#  BusyBox (core utilities), Bash, util-linux, e2fsprogs, kmod, eudev
# =============================================================================

# Merge before installing BusyBox so its applet links use the final layout.
merge_usr() (
    shopt -s nullglob dotglob
    local dir target entry
    for dir in bin sbin lib lib64; do
        if [[ "$dir" == lib64 && "$ARCH" != x86_64 ]]; then continue; fi
        target="usr/${dir%64}"
        mkdir -p "${ROOTFS}/$target"
        if [[ -L "${ROOTFS}/$dir" ]]; then
            [[ "${ROOTFS}/$dir" -ef "${ROOTFS}/$target" ]] || die "Unexpected link at $ROOTFS/$dir"
            continue
        fi
        if [[ -d "${ROOTFS}/$dir" ]]; then
            for entry in "${ROOTFS}/$dir"/*; do
                mv -nT "$entry" "${ROOTFS}/$target/${entry##*/}"
            done
            rmdir "${ROOTFS}/$dir" || die "Conflicting files in $ROOTFS/$dir and $ROOTFS/$target. Use a fresh build directory."
        fi
        ln -s "$target" "${ROOTFS}/$dir"
    done
)

build_base_system() (
    target_packages
    banner "Phase 2 — Building Base System"
    local WORK="${BUILD_DIR}/work"
    local TARGET
    [[ "$ARCH" == "x86_64" ]] && TARGET="x86_64-jenteck-linux-gnu" \
                               || TARGET="i686-jenteck-linux-gnu"
    export PATH="${BUILD_DIR}/toolchain/bin:${PATH}"
    local CROSS="${BUILD_DIR}/toolchain/bin/${TARGET}"
    # GCC 14 turned several old-C mistakes into hard errors (e.g. bash's termcap
    # calls write() without <unistd.h>). Keep them as warnings for upstream tarballs.
    local CF="-O2 -Wno-error=implicit-function-declaration -Wno-error=implicit-int -Wno-error=int-conversion -Wno-error=incompatible-pointer-types"

    # ── 2.1 BusyBox ─────────────────────────────────────────────────────────
    # Resuming skips Phase 1. Check the actual target headers before fetching sources.
    [[ -x "${CROSS}-gcc" ]] || die "Missing ${CROSS}-gcc. Run Phase 1 for ${ARCH} first."
    if [[ ! -r "${ROOTFS}/usr/include/byteswap.h" ]] ||
       ! "${CROSS}-gcc" --sysroot="${ROOTFS}" -E -x c -include byteswap.h /dev/null >/dev/null; then
        die "Cannot use byteswap.h in ${ROOTFS}/usr/include. Rebuild Phase 1 with a fresh JENTECK_BUILD_ROOT."
    fi
    merge_usr
    # The final cross compiler installs shared runtimes under its own prefix.
    local lib src
    for lib in libgcc_s.so.1 libstdc++.so.6; do
        src=$("${CROSS}-gcc" -print-file-name="$lib")
        [[ "$src" == "${BUILD_DIR}/toolchain/"* && -f "$src" ]] ||
            die "Missing target runtime $lib from final GCC"
        install -m 755 "$src" "${ROOTFS}/usr/lib/$lib"
    done
    local busybox_args=(ARCH="${ARCH}" CROSS_COMPILE="${CROSS}-" CONFIG_SYSROOT="${ROOTFS}")
    info "Building BusyBox …"
    fetch "${BUSYBOX_MIRROR}/busybox-${BUSYBOX_VER}.tar.bz2"
    xtract "busybox-${BUSYBOX_VER}.tar.bz2"
    pushd "${WORK}/busybox-${BUSYBOX_VER}" >/dev/null
      make "${busybox_args[@]}" defconfig
      # Enable static build so initramfs works without shared libs
      sed -i 's/# CONFIG_STATIC is not set/CONFIG_STATIC=y/' .config
      sed -i 's/CONFIG_TC=y/# CONFIG_TC is not set/' .config  # avoid iproute2 dep
      make "${busybox_args[@]}" -j"${JOBS}"
      make "${busybox_args[@]}" \
           CONFIG_PREFIX="${ROOTFS}" install
    popd >/dev/null

    # ── 2.2 Bash ────────────────────────────────────────────────────────────
    info "Building Bash …"
    fetch "${GNU_MIRROR}/bash/bash-${BASH_VER}.tar.gz"
    xtract "bash-${BASH_VER}.tar.gz"
    pushd "${WORK}/bash-${BASH_VER}" >/dev/null
      ./configure --prefix=/usr --host="${TARGET}" \
        --build="${MACHTYPE}" --without-bash-malloc \
        CC="${CROSS}-gcc" CFLAGS="${CF}"
      make -j"${JOBS}"
      make DESTDIR="${ROOTFS}" install
      ln -sf bash "${ROOTFS}/usr/bin/sh"
    popd >/dev/null

    # ── 2.3 util-linux ──────────────────────────────────────────────────────
    info "Building util-linux …"
    fetch "https://www.kernel.org/pub/linux/utils/util-linux/v${UTIL_LINUX_VER%.*}/util-linux-${UTIL_LINUX_VER}.tar.xz"
    xtract "util-linux-${UTIL_LINUX_VER}.tar.xz"
    # Stage as the runner user. /lib already links to /usr/lib, so avoid
    # relocating shared libraries through that alias during make install.
    pushd "${WORK}/util-linux-${UTIL_LINUX_VER}" >/dev/null
      ./configure --prefix=/usr --host="${TARGET}" --build="${MACHTYPE}" \
        --bindir=/usr/bin --sbindir=/usr/sbin --libdir=/usr/lib \
        --disable-makeinstall-chown --disable-makeinstall-setuid \
        --disable-chfn-chsh --disable-login --disable-nologin \
        --disable-su --disable-setpriv --disable-runuser \
        --disable-pylibmount --disable-liblastlog2 --disable-pam-lastlog2 --disable-static \
        --without-python --without-ncurses --without-ncursesw --without-tinfo \
        ADJTIME_PATH=/var/lib/hwclock/adjtime \
        CC="${CROSS}-gcc" CFLAGS="${CF}"
      make -j"${JOBS}"
      make DESTDIR="${ROOTFS}" install
    popd >/dev/null

    # ── 2.4 e2fsprogs ───────────────────────────────────────────────────────
    info "Building e2fsprogs …"
    fetch "https://www.kernel.org/pub/linux/kernel/people/tytso/e2fsprogs/v${E2FSPROGS_VER}/e2fsprogs-${E2FSPROGS_VER}.tar.gz"
    xtract "e2fsprogs-${E2FSPROGS_VER}.tar.gz"
    pushd "${WORK}/e2fsprogs-${E2FSPROGS_VER}" >/dev/null
      ./configure --prefix=/usr --host="${TARGET}" --build="${MACHTYPE}" \
        --sysconfdir=/etc --enable-elf-shlibs --disable-nls --disable-fuse2fs \
        --disable-libblkid --disable-libuuid --disable-uuidd --disable-fsck \
        CC="${CROSS}-gcc" CFLAGS="${CF}"
      make -j"${JOBS}"
      make DESTDIR="${ROOTFS}" install
    popd >/dev/null

    # ── 2.5 kmod ────────────────────────────────────────────────────────────
    info "Building kmod …"
    fetch "https://www.kernel.org/pub/linux/utils/kernel/kmod/kmod-${KMOD_VER}.tar.xz"
    xtract "kmod-${KMOD_VER}.tar.xz"
    pushd "${WORK}/kmod-${KMOD_VER}" >/dev/null
      ./configure --disable-manpages --prefix=/usr --host="${TARGET}" --build="${MACHTYPE}" \
        CC="${CROSS}-gcc" CFLAGS="${CF}"
      make -j"${JOBS}"
      make DESTDIR="${ROOTFS}" install
      for tool in depmod insmod modinfo modprobe rmmod lsmod; do
          ln -sfv ../bin/kmod "${ROOTFS}/usr/sbin/${tool}"
      done
    popd >/dev/null

    # ── 2.6 eudev (udev without systemd) ────────────────────────────────────
    info "Building eudev …"
    fetch "https://github.com/eudev-project/eudev/releases/download/v${EUDEV_VER}/eudev-${EUDEV_VER}.tar.gz"
    xtract "eudev-${EUDEV_VER}.tar.gz"
    pushd "${WORK}/eudev-${EUDEV_VER}" >/dev/null
      ./configure --prefix=/usr --host="${TARGET}" --build="${MACHTYPE}" \
        --bindir=/usr/sbin --sbindir=/usr/sbin --sysconfdir=/etc \
        --disable-manpages CC="${CROSS}-gcc" CFLAGS="${CF}"
      make -j"${JOBS}"
      make DESTDIR="${ROOTFS}" install
    popd >/dev/null

    chmod 1777 "${ROOTFS}/tmp"

    info "✔ Base system complete."
)
