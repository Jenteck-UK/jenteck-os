# Jenteck OS Desktop

Desktop adds X11, Xfce, LightDM, the Jenteck-Dark theme and the GTK
installer. Follow the [host setup and clone instructions](../README.md#build-an-iso)
first. From the repository root, build the 64-bit edition with

```bash
cd desktop
./build.sh x86_64
```

The image is written to `desktop/output/jenteck-os-x86_64.iso` relative to
the repository root. For 32-bit, use `./build.sh i686` from this directory.

## Resume from the desktop directory

Choose one command after all earlier phases have completed. Keep the
same [build root](../README.md#resume-a-build) and architecture.

| Task | Command |
|---|---|
| Resume at X11 | `START_PHASE=8 ./build.sh x86_64` |
| Resume at Xfce | `START_PHASE=9 ./build.sh x86_64` |
| Rebuild initramfs and ISO | `START_PHASE=13 ./build.sh x86_64` |
| Assemble only the ISO | `START_PHASE=14 ./build.sh x86_64` |

## Live session and installation

[Test the ISO in QEMU](../README.md#test-in-qemu) first. The desktop
uses LightDM. Run `jenfetch` in a terminal to display system information.

**Install Now erases the entire selected disk.** Manual partitioning is
disabled. For an installation test, attach only an empty, disposable
virtual disk of at least 10 GiB to the VM. Keep the ISO attached.

Open **Install Jenteck OS** or run `jenteck-install` in the live desktop.
Choose the target disk, review the EFI and root partitions, choose
whether to include 2 GiB of swap, then enter locale and account settings.
Check the disk and layout on the summary screen before proceeding.
The installer filters out mounted and read-only disks.

## Flatpak

Check configured remotes with `flatpak remotes`. If Flathub is absent,
add it before installing an application.

```bash
flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
flatpak install flathub org.mozilla.firefox
flatpak run org.mozilla.firefox
```
