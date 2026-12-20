#!/usr/bin/env bash
set -euo pipefail
: "${EDITION:?}" "${ARCH:?}" "${STAGE:?}" "${JENTECK_BUILD_ROOT:?}"
builder="$EDITION"
case "$EDITION" in
    desktop|server) ;;
    server-core) builder=server; export JENTECK_SERVER_CORE=1;;
    *) exit 2;;
esac
case "$ARCH" in x86_64|i686) ;; *) exit 2;; esac
case "$STAGE" in
    bootstrap|libc|final)
        export START_PHASE=1 END_PHASE=1 TOOLCHAIN_PART="$STAGE";;
    base) export START_PHASE=2 END_PHASE=2;;
    kernel) export START_PHASE=3 END_PHASE=3;;
    system) export START_PHASE=4 END_PHASE=7;;
    x11) [[ "$EDITION" == desktop ]]; export START_PHASE=8 END_PHASE=8;;
    desktop) [[ "$EDITION" == desktop ]]; export START_PHASE=9 END_PHASE=12;;
    iso)
        if [[ "$EDITION" == desktop ]]; then
            export START_PHASE=13 END_PHASE=14
        else
            export START_PHASE=8 END_PHASE=9
        fi;;
    *) echo "Unknown stage: $STAGE" >&2; exit 2;;
esac

bash "$builder/build.sh" "$ARCH"
df -h "$JENTECK_BUILD_ROOT"

if [[ "$STAGE" == iso ]]; then
    iso="$builder/output/jenteck-os-$ARCH.iso"
    test -s "$iso"
    # Verify the image is readable and contains the required live-boot files.
    for entry in boot/vmlinuz boot/initramfs.img boot/grub/grub.cfg live/filesystem.squashfs; do
        xorriso -indev "$iso" -find "/$entry" -type f -exec lsdl -- 2>/dev/null |
            grep -F "/$entry"
    done
    xorriso -indev "$iso" -report_el_torito plain
    out="${RUNNER_TEMP:?}/jenteck-release"
    mkdir -p "$out"
    name="jenteck-os-$EDITION-$ARCH.iso"
    mv "$iso" "$out/$name"
    (cd "$out" && sha256sum "$name" > "$name.sha256")
fi
