#!/usr/bin/env bash
# =============================================================================
#  Jenteck OS — Package Versions
#  Edit here to upgrade any component.
# =============================================================================

# ── Toolchain ────────────────────────────────────────────────────────────────
BINUTILS_VER="2.42"
GCC_VER="14.1.0"
GLIBC_VER="2.39"
MPFR_VER="4.2.1"
GMP_VER="6.3.0"
MPC_VER="1.3.1"

# ── Kernel ───────────────────────────────────────────────────────────────────
LINUX_VER="6.9.3"

# ── Core userland ────────────────────────────────────────────────────────────
BUSYBOX_VER="1.36.1"
BASH_VER="5.2.21"
UTIL_LINUX_VER="2.40.1"
E2FSPROGS_VER="1.47.1"
KMOD_VER="32"
UDEV_VER="256"        # systemd-udev standalone via eudev
EUDEV_VER="3.2.14"

# ── Bootloader ───────────────────────────────────────────────────────────────
GRUB_VER="2.12"

# ── Flatpak stack ────────────────────────────────────────────────────────────
# Built from source so we don't need a parent distro
GLIB_VER="2.80.3"
LIBXML2_VER="2.13.1"
OSTREE_VER="2024.6"
BUBBLEWRAP_VER="0.9.0"
XDGDBUSPROXY_VER="0.1.5"
DBUS_VER="1.16.6"
DBUS_SHA256="b22886548ec21a2a8347b47f32f0b97ec911c4cac86c421dc1e9ac52ed4d354a"
FLATPAK_VER="1.15.8"

# ── Download mirrors ─────────────────────────────────────────────────────────
GNU_MIRROR="https://ftp.gnu.org/gnu"
KERNEL_MIRROR="https://cdn.kernel.org/pub/linux/kernel/v6.x"
BUSYBOX_MIRROR="https://busybox.net/downloads"
GRUB_MIRROR="https://ftp.gnu.org/gnu/grub"
GLIB_MIRROR="https://download.gnome.org/sources/glib/2.80"
FLATPAK_MIRROR="https://github.com/flatpak/flatpak/releases/download/${FLATPAK_VER}"
OSTREE_MIRROR="https://github.com/ostreedev/ostree/releases/download/v${OSTREE_VER}"

# D-Bus and GLib prerequisites
EXPAT_VER="2.6.2"
ZLIB_VER="1.3.1"
# SHA-256 of the upstream .tar.xz release asset.
ZLIB_SHA256="38ef96b8dfe510d42707d9c781877914792541133e1870841463bfa73f883e32"
LIBFFI_VER="3.4.6"
PCRE2_VER="10.43"
OPENSSL_VER="3.3.1"
