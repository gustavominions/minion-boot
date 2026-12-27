ifeq ($(OS),Windows_NT)
PYTHON ?= python
CROSS ?= i686-elf-
else
PYTHON ?= python3
endif
QEMU ?= qemu-system-i386
QEMU_FLAGS ?= -global e1000.romfile=
IMAGE = build/minion-boot.img
VM = $(QEMU) $(QEMU_FLAGS) -m 64M -drive format=raw,file=$(IMAGE),if=ide,snapshot=on -no-reboot -debugcon stdio

.PHONY: all clean run debug inspect test
all: $(IMAGE)

build:
	$(PYTHON) -c "from pathlib import Path; Path('build').mkdir(exist_ok=True)"

build/minion.bin: assets/minion.braille.txt tools/braille.py | build
	$(PYTHON) tools/braille.py

build/mbr.bin: boot/mbr.asm | build
	nasm -Werror -f bin $< -o $@

build/stage2.bin: boot/stage2.asm boot/video.asm boot/memory.asm boot/usable.inc boot/fat16.asm boot/elf32.asm include/bootinfo.inc include/text.inc build/minion.bin
	nasm -Werror -f bin $< -o $@

build/entry.o: kernel/entry.asm include/bootinfo.inc include/text.inc | build
	nasm -Werror -f elf32 -g -F dwarf $< -o $@

build/kernel.elf: build/entry.o kernel/linker.ld
	$(CROSS)ld -m elf_i386 -nostdlib -n -T kernel/linker.ld -z max-page-size=0x1000 -o $@ $<

$(IMAGE): build/mbr.bin build/stage2.bin build/kernel.elf tools/image.py
	$(PYTHON) tools/image.py

run: all
	$(VM)

debug: all
	$(VM) -S -s

inspect: all
	$(CROSS)readelf -h -l build/kernel.elf
	$(PYTHON) tools/image.py --check

test: all
	$(PYTHON) -m unittest discover -s tests

clean:
	$(PYTHON) -c "import shutil; shutil.rmtree('build', ignore_errors=True)"
