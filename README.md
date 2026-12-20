# Jenteck OS

```
     ██╗███████╗███╗   ██╗████████╗███████╗ ██████╗██╗  ██╗
     ██║██╔════╝████╗  ██║╚══██╔══╝██╔════╝██╔════╝██║ ██╔╝
     ██║█████╗  ██╔██╗ ██║   ██║   █████╗  ██║     █████╔╝
██   ██║██╔══╝  ██║╚██╗██║   ██║   ██╔══╝  ██║     ██╔═██╗
╚█████╔╝███████╗██║ ╚████║   ██║   ███████╗╚██████╗██║  ██╗
 ╚════╝ ╚══════╝╚═╝  ╚═══╝   ╚═╝   ╚══════╝ ╚═════╝╚═╝  ╚═╝
```

Jenteck OS is a Linux distribution built from upstream sources. Choose
[Desktop](desktop/README.md) for Xfce and the graphical installer or
[Server](server/README.md) for a console environment. Both builders target
`x86_64` and `i686`. These are development builds. Test in a disposable VM
before using an image on hardware.

## Build an ISO

Use a Debian, Ubuntu or Linux Mint host with Bash, internet access and
sudo privileges. The builders check Debian packages and may invoke
`sudo apt-get` to install missing dependencies. Run the builder as your
regular user so the build files stay writable.

### 1. Prepare the host

Install Git and the common build tools, including Meson and Ninja for
the Flatpak phase in both editions.

```bash
sudo apt update
sudo apt install -y git wget curl rsync xz-utils bzip2 pkg-config \
    build-essential bison flex texinfo gawk bc cpio libelf-dev libssl-dev \
    xorriso mtools genisoimage squashfs-tools dosfstools parted python3 \
    meson ninja-build grub-pc-bin grub-efi-amd64-bin grub-efi-ia32-bin
```

For Desktop, also install these packages.

```bash
sudo apt install -y python3-pip cmake libxcb1-dev libx11-dev python3-gi \
    python3-gi-cairo gir1.2-gtk-3.0 grub2-common grub-common
```

### 2. Get the source

```bash
git clone https://github.com/Jenteck-UK/jenteck-os.git
cd jenteck-os
```

If you already have a checkout, open a terminal at its root instead.
Each edition has its own executable `build.sh`.

### 3. Choose one build

Run **one** command from the repository root. Each example uses a
subshell so your terminal stays at the root.

| Edition | Architecture | Command | Generated ISO |
|---|---|---|---|
| Desktop | 64-bit | `(cd desktop && ./build.sh x86_64)` | `desktop/output/jenteck-os-x86_64.iso` |
| Desktop | 32-bit | `(cd desktop && ./build.sh i686)` | `desktop/output/jenteck-os-i686.iso` |
| Server | 64-bit | `(cd server && ./build.sh x86_64)` | `server/output/jenteck-os-x86_64.iso` |
| Server | 32-bit | `(cd server && ./build.sh i686)` | `server/output/jenteck-os-i686.iso` |

To limit parallel compilation, use a command such as
`(cd desktop && JOBS=4 ./build.sh x86_64)`.

## Free cloud builds

Open [Actions → Jenteck OS Cloud Build](https://github.com/Jenteck-UK/jenteck-os/actions/workflows/cloud-build.yml), select **Run workflow**, then choose an edition and architecture. For a first boot test choose `server-core` and `x86_64`. This optional console image skips Flatpak and retains the LFS compiler, Base, kernel, bootloader, configuration and ISO steps. The regular `server` and `desktop` builds still request Flatpak. Their dependency chains remain experimental. Flatpak is configured for per-user operation because the image lacks the polkit system helper. Start a fresh workflow after changing build scripts because rerunning an old job uses its original commit. Enable **publish** only if you want an experimental prerelease after a successful build on main.

The manual workflow only runs in this canonical public repository and uses standard `ubuntu-24.04` runners (no larger runners, paid services, or external credentials). GitHub's standard public-runner usage is free; keep the repository public and avoid enabling paid storage. See [GitHub Actions billing](https://docs.github.com/en/actions/concepts/billing-and-usage).

Separate jobs compile the bootstrap GCC/binutils, headers and glibc, final GCC/C++ runtime, base system, kernel, Flatpak/config, and (Desktop only) X11 and Xfce, then assemble the ISO. Each job transfers a checksummed tar archive of the installed toolchain, root filesystem and ISO staging files. The fixed build root preserves compiler sysroot paths; extracted source and object trees are not transferred. Checkpoints and final CI artifacts expire after three days. Download the edition/architecture ISO and SHA-256 checksum from the successful workflow run. The optional prerelease contains the same files.

If a stage fails, inspect its log and rerun failed jobs before the preceding checkpoint expires (otherwise rerun the whole workflow). Each standard runner has limited disk and a six-hour job limit; especially large packages may need further subdivision. ISO contents are checked, not booted; test in a disposable VM before use. Source builds may expose upstream dependency or download failures.

## Resume a build

`START_PHASE` runs the specified phase **and every following phase**.
Use the same edition, architecture and build directory as before.
Only skip phases that completed successfully.

| Phase | Desktop | Server |
|---|---|---|
| 1 | Cross-toolchain and glibc | Cross-toolchain and glibc |
| 2 | Base system | Base system |
| 3 | Linux kernel | Linux kernel |
| 4 | GRUB | GRUB |
| 5 | Flatpak | Flatpak |
| 6 | jenfetch | jenfetch |
| 7 | Branding and init | Branding and init |
| 8 | X11 stack | Initramfs |
| 9 | Xfce | ISO assembly |
| 10 | LightDM | — |
| 11 | Theme and defaults | — |
| 12 | Graphical installer | — |
| 13 | Initramfs | — |
| 14 | ISO assembly | — |

For example, after Desktop Phase 1 succeeds, resume at the base system
from the repository root.

```bash
(cd desktop && START_PHASE=2 ./build.sh x86_64)
```

### Recover from missing headers or permission errors

If the target compiler or glibc headers such as `byteswap.h` are missing,
or a previous build is unwritable, restart at Phase 1 with a fresh
user-owned directory. From the repository root, this Desktop example
creates a unique directory and prints its path for later use.

```bash
export JENTECK_BUILD_ROOT="$(mktemp -d "$HOME/jenteck-desktop.XXXXXXXX")"
printf '%s\n' "$JENTECK_BUILD_ROOT"
(cd desktop && START_PHASE=1 ./build.sh x86_64)
```

For Server, change both occurrences of `desktop` to `server`. Save the
printed path. In a new terminal, set `JENTECK_BUILD_ROOT` to that same
absolute path before resuming. Running `mktemp` again starts a different
build. Keep separate roots for each edition. The builder appends the
architecture to this path. ISO output still goes in the edition's
`output/` directory.

## Test in QEMU

Install `qemu-system-x86` on the host. From the repository root, boot
the completed Desktop ISO in a BIOS VM with no hard disk attached.

```bash
qemu-system-x86_64 -m 2G -cdrom desktop/output/jenteck-os-x86_64.iso -boot d
```

For Server, substitute `server/output/` for `desktop/output/`. For i686,
use `qemu-system-i386` and the matching i686 image. UEFI testing requires
separate firmware such as OVMF.

## Repository layout

Each edition contains `build.sh`, package versions in `scripts/versions.sh`,
phase scripts in `scripts/`, Meson cross files in `config/` and live
system files in `rootfs-overlay/`. The default working directory is
`build/<architecture>/` inside the edition.

Run the repository checks from the root. These checks use temporary
build directories and simulated installer disks.

```bash
bash tests/build-smoke.sh
python3 tests/installer.py
```

## Licence

See [LICENSE](LICENSE) for the GNU GPL version 3 text. Upstream packages
retain their own licences.
