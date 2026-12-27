# minion-boot

BIOS bootloader and tiny x86-32 kernel (both in NASM) that loads `KERNEL.ELF` off a FAT16 filesystem and takes over the same VGA screen to display some info and halt.

![Image of kernel running in QEMU, with Minion shown above entry point and memory size](assets/boot.png)

The Minion is initially represented as a few lines of Braille (see [`assets/minion.braille.txt`](assets/minion.braille.txt)), and each Braille character is packed into a byte. The VGA code in [`boot/video.asm`](boot/video.asm) then draws each raised dot as a 2x2 square.

## Running

To build and run you'll need GNU Make, NASM, Python 3, GNU binutils with i386-ELF support, and `qemu-system-i386`. If you're on Windows then the `Makefile` will look for `i686-elf-ld` and `i686-elf-readelf` instead. Then,

```sh
make run
```

will produce `build/minion-boot.img` and boot it in QEMU with an IDE disk and 64 MiB of RAM. You can also specify `DISK=virtio` on the `make` command line to use a VirtIO disk instead.

QEMU's terminal will mirror the output on the VGA screen, so once you see "`MINION KERNEL RUNNING`" appear, that's all you're going to get and you might as well close QEMU.

## Boot Process

The MBR ([`boot/mbr.asm`](boot/mbr.asm)) reads the first 32 sectors from LBA 1 onwards, checks their checksum and transfers control to `0x8000`. Stage 2 ([`boot/stage2.asm`](boot/stage2.asm)) follows a FAT16 cluster chain to load `KERNEL.ELF` into memory starting at `0x20000` (the file can be fragmented).

After switching to protected mode, the ELF loader ([`boot/elf32.asm`](boot/elf32.asm)) verifies that all loadable ELF segments fit into the available (and non-overlapping) physical memory, loads them in and clears the rest of each segment, and jumps to the ELF entry point.

If you run `make debug`, you can connect to QEMU from GDB in another terminal (and it helps if your GDB is built with XML support so that it understands QEMU's register descriptions):

```gdb
file build/kernel.elf
target remote localhost:1234
hbreak *_start
continue
info registers eax ebx eip
```

At `_start` ([`kernel/entry.asm`](kernel/entry.asm)) you should find `EAX=0x54424e4d` ("`MNBT`") and `EBX` pointing to `boot_info` ([`include/bootinfo.inc`](include/bootinfo.inc)) located at `0x5700`. This particular kernel is linked to start at `0x100000`.

## Bad Cluster Chain

Both FATs in the provided disk image have the first cluster of `KERNEL.ELF` marked as unused, although it's still listed in the directory. Unfortunately that means the bootloader is out of luck when it tries to follow the chain.

![Minion-boot stops with error E204 (BAD CLUSTER CHAIN), fourth progress indicator is red](assets/chain.png)

`make test` will create various (temporary) disk images and boot them up with QEMU to test such cases, and also compare the bytes loaded into RAM and the Minion on the screen, pixel by pixel. `make inspect` just checks out the disk image and dumps ELF headers without starting QEMU.