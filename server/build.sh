#!/usr/bin/env bash
set -euo pipefail

ARCH="${1:-x86_64}"
[[ "$ARCH" != "x86_64" && "$ARCH" != "i686" ]] && {
    echo "Usage: $0 [x86_64|i686]"; exit 1
}

JOBS="${JOBS:-$(nproc)}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BUILD_ROOT="${JENTECK_BUILD_ROOT:-${SCRIPT_DIR}/build}"
[[ "$BUILD_ROOT" == /* ]] || { echo "JENTECK_BUILD_ROOT must be an absolute path" >&2; exit 1; }
BUILD_DIR="${BUILD_ROOT}/${ARCH}"
ROOTFS="${BUILD_DIR}/rootfs"
ISO_STAGING="${BUILD_DIR}/iso"
OUTPUT="${SCRIPT_DIR}/output"

source "${SCRIPT_DIR}/scripts/versions.sh"
source "${SCRIPT_DIR}/scripts/functions.sh"
source "${SCRIPT_DIR}/scripts/01-toolchain.sh"
source "${SCRIPT_DIR}/scripts/02-base-system.sh"
source "${SCRIPT_DIR}/scripts/03-kernel.sh"
source "${SCRIPT_DIR}/scripts/04-bootloader.sh"
source "${SCRIPT_DIR}/scripts/05-flatpak.sh"
source "${SCRIPT_DIR}/scripts/06-jenfetch-config.sh"
source "${SCRIPT_DIR}/scripts/08-initramfs-iso.sh"

START_PHASE="${START_PHASE:-1}"
END_PHASE="${END_PHASE:-9}"
[[ "$START_PHASE" =~ ^[1-9][0-9]*$ && "$END_PHASE" =~ ^[1-9][0-9]*$ ]] &&
    (( START_PHASE <= END_PHASE && END_PHASE <= 9 )) || {
    echo "Invalid phase range (expected 1..9)" >&2; exit 1;
}

banner "Jenteck OS Builder"
echo -e "  Arch:   ${ARCH}\n  Jobs:   ${JOBS}\n  Output: ${OUTPUT}\n"

run_phase() {
    local num="$1" name="$2" fn="$3"
    if (( num >= START_PHASE && num <= END_PHASE )); then
        $fn
    else
        info "Skipping Phase ${num} (${name})"
    fi
}

check_host_deps; prepare_dirs
run_phase 1 "Toolchain"   build_toolchain
run_phase 2 "Base System" build_base_system
run_phase 3 "Kernel"      install_kernel
run_phase 4 "Bootloader"  install_bootloader
if [[ "${JENTECK_SERVER_CORE:-0}" != 1 ]]; then
    run_phase 5 "Flatpak" install_flatpak
fi
run_phase 6 "jenfetch"    install_jenfetch
run_phase 7 "Config"      install_jenteck_config
run_phase 8 "Initramfs"   build_initramfs
run_phase 9 "ISO"         assemble_iso

if (( END_PHASE < 9 )); then
    banner "Completed phases ${START_PHASE}–${END_PHASE}"
    exit 0
fi

banner "Done → output/jenteck-os-${ARCH}.iso"
echo "  Flash:  sudo dd if=output/jenteck-os-${ARCH}.iso of=/dev/sdX bs=4M status=progress"
echo "  QEMU:   qemu-system-${ARCH} -m 2G -cdrom output/jenteck-os-${ARCH}.iso -boot d"
