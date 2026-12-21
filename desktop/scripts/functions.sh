#!/usr/bin/env bash
# =============================================================================
#  Jenteck OS — Build Functions
# =============================================================================

RED='\033[0;31m'; GRN='\033[0;32m'; YEL='\033[1;33m'
CYN='\033[0;36m'; BLD='\033[1m'; RST='\033[0m'

banner() { echo -e "\n${CYN}${BLD}══════════════════════════════════════${RST}"; \
           echo -e "${CYN}${BLD}  $1${RST}"; \
           echo -e "${CYN}${BLD}══════════════════════════════════════${RST}\n"; }
info()   { echo -e "${GRN}[+]${RST} $*"; }
warn()   { echo -e "${YEL}[!]${RST} $*"; }
die()    { echo -e "${RED}[✗]${RST} $*" >&2; exit 1; }

# ── Host dependency check ────────────────────────────────────────────────────
check_host_deps() {
    banner "Checking host dependencies"
    local deps=(
        # Core build tools
        wget curl rsync xz-utils bzip2 pkg-config git build-essential gettext kmod libglib2.0-dev-bin gperf python3-setuptools bison flex texinfo gawk
        bc cpio xorriso mtools genisoimage squashfs-tools
        dosfstools parted python3 python3-pip cmake ninja-build
        # Kernel & initramfs
        libelf-dev libssl-dev
        # GRUB
        grub-pc-bin grub-efi-amd64-bin grub-efi-ia32-bin
        # X11 / graphics build deps (headers on host for cross-compile checks)
        libxcb1-dev libx11-dev
        # Meson for cross builds
        meson
        # Python GTK3 for installer (runs on target; python3-gi needed on live system)
        python3-gi python3-gi-cairo gir1.2-gtk-3.0
        # Runtime tools the installer calls (must exist on the live ISO)
        grub2-common grub-common
    )
    local missing=()
    for d in "${deps[@]}"; do
        dpkg -s "$d" &>/dev/null || missing+=("$d")
    done
    if [[ ${#missing[@]} -gt 0 ]]; then
        warn "Installing missing packages: ${missing[*]}"
        sudo apt-get update -qq
        sudo apt-get install -y "${missing[@]}"
    fi
    info "All host dependencies satisfied."
}

# Restrict dependency discovery to installed target packages. Run inside
# a subshell so native tools (especially the kernel build) keep host defaults.
target_packages() {
    export PKG_CONFIG_PATH=""
    export PKG_CONFIG_LIBDIR="${ROOTFS}/usr/lib/pkgconfig:${ROOTFS}/usr/share/pkgconfig"
    export PKG_CONFIG_SYSROOT_DIR="${ROOTFS}"
    export PKG_CONFIG=pkg-config
    unset CPATH C_INCLUDE_PATH CPLUS_INCLUDE_PATH LIBRARY_PATH
}

# ── Directory setup ──────────────────────────────────────────────────────────
prepare_dirs() {
    banner "Preparing build directories"
    local dir
    for dir in "${BUILD_DIR}"/{sources,toolchain,work,rootfs,iso}; do
        if ! mkdir -p "$dir" || [[ ! -w "$dir" || ! -x "$dir" ]]; then
            die "Cannot write to $dir. Start at Phase 1 with JENTECK_BUILD_ROOT set to a fresh absolute path you own."
        fi
    done
    mkdir -p "${ROOTFS}"/{bin,sbin,lib,lib64,usr/{bin,sbin,lib,share}} \
        "${ROOTFS}"/{etc/{jenteck,flatpak/remotes.d},var/{lib/flatpak,log}} \
        "${ROOTFS}"/{proc,sys,dev,run,tmp,home,root,boot/grub,media,mnt}
    mkdir -p "${ISO_STAGING}"/{boot/grub,EFI/BOOT,live}
    mkdir -p "${OUTPUT}"
    info "Directories ready."
}

# ── Download helper ──────────────────────────────────────────────────────────
valid_download() {
    local file="$1" expected="$2" actual
    [[ -s "$file" ]] || return 1
    [[ -n "$expected" ]] || return 0
    actual=$(sha256sum < "$file") || return 1
    [[ "${actual%% *}" == "$expected" ]]
}

fetch() {
    local url="$1" dest="${BUILD_DIR}/sources/$(basename "$1")" expected="${2:-}"
    if valid_download "$dest" "$expected"; then
        info "Already downloaded: $(basename "$1")"
        return 0
    fi
    if [[ -s "$dest" ]]; then
        warn "Invalid cached checksum for $dest. Downloading again."
        unlink "$dest" || die "Cannot remove invalid archive $dest"
    fi
    # Mirrors may use different filenames. Always cache under the first name.
    local partial source limit=30m
    local sources=("$url")
    if [[ -n "${3:-}" ]]; then
        [[ -n "$expected" ]] || die "A mirror requires a checksum"
        sources+=("$3")
        limit=90s
    fi
    for source in "${sources[@]}"; do
        info "Downloading ${dest##*/} from $source (limit $limit)"
        partial=$(mktemp "${dest}.part.XXXXXXXX") || die "Cannot write to ${BUILD_DIR}/sources"
        if timeout -k 5s "$limit" wget -nv --show-progress -O "$partial" \
            --timeout=20 --tries=2 --waitretry=3 "$source"; then
            if valid_download "$partial" "$expected"; then
                mv -fT "$partial" "$dest" || die "Cannot store $dest"
                return 0
            fi
            warn "Empty download or SHA-256 mismatch for $source"
        else
            warn "Download failed for $source (exit $?)"
        fi
        unlink "$partial" || die "Cannot remove $partial"
    done
    die "All download attempts failed for ${dest##*/}"
}

# ── Extract helper ───────────────────────────────────────────────────────────
xtract() {
    local tarball="${BUILD_DIR}/sources/$1" dest="${BUILD_DIR}/work"
    info "Extracting $1 …"
    tar -xf "$tarball" -C "$dest"
}

# ── chroot helper ────────────────────────────────────────────────────────────
jt_chroot() {
    sudo chroot "${ROOTFS}" /usr/bin/env -i \
        HOME=/root TERM=linux PATH=/usr/bin:/usr/sbin:/bin:/sbin \
        /bin/bash --login -c "$*"
}
