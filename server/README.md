# Jenteck OS Server

Server builds a console-based live image. It skips X11, Xfce, LightDM
and the graphical installer. Follow the [host setup and clone instructions](../README.md#build-an-iso)
first. From the repository root, build the 64-bit edition with

```bash
cd server
./build.sh x86_64
```

The image is written to `server/output/jenteck-os-x86_64.iso` relative to
the repository root. For 32-bit, use `./build.sh i686` from this directory.

## Resume from the server directory

Choose one command after all earlier phases have completed. Keep the
same [build root](../README.md#resume-a-build) and architecture.

| Task | Command |
|---|---|
| Resume at the base system | `START_PHASE=2 ./build.sh x86_64` |
| Resume at Flatpak | `START_PHASE=5 ./build.sh x86_64` |
| Rebuild initramfs and ISO | `START_PHASE=8 ./build.sh x86_64` |
| Assemble only the ISO | `START_PHASE=9 ./build.sh x86_64` |

## Test the live console

Install `qemu-system-x86` on the host. From the server directory, run

```bash
qemu-system-x86_64 -m 2G -cdrom output/jenteck-os-x86_64.iso -boot d
```

The live console starts a root shell. Use an isolated VM for testing.
Run `jenfetch` to inspect the system and `flatpak remotes` to check
configured remotes. Live session changes are temporary.
