import sys
from pathlib import Path
from struct import pack, pack_into, unpack_from

build = Path("build")
image = build / "minion-boot.img"
start = 2048
sectors = 131072
fat_sectors = 128
cluster = 2048
volume = start * 512
fat = volume + 512
root = fat + 2 * fat_sectors * 512
data = root + 512 * 32

def check_elf(elf):
    if not 52 <= len(elf) <= 0x60000 or elf[:7] != b"\x7fELF\x01\x01\x01":
        raise ValueError("invalid ELF32 file")
    kind, arch, version, entry, ph = unpack_from("<HHIII", elf, 16)
    size, stride, count = unpack_from("<HHH", elf, 40)
    if (kind, arch, version, size, stride) != (2, 3, 1, 52, 32):
        raise ValueError("expected i386 ET_EXEC")
    if not 1 <= count <= 16 or ph < size or ph + count * stride > len(elf):
        raise ValueError("bad program header table")
    ranges = []
    executable = False
    for i in range(count):
        kind, off, va, pa, n, mem, flags, align = unpack_from("<8I", elf, ph + i * stride)
        if not kind:
            continue
        end = pa + mem
        if kind != 1 or va != pa or not 0x100000 <= pa < end < 2**32:
            raise ValueError(f"bad load address in segment {i}")
        if n > mem or off + n > len(elf):
            raise ValueError(f"bad size in segment {i}")
        if align and (align & (align - 1) or (pa - off) % align):
            raise ValueError(f"bad alignment in segment {i}")
        if any(pa < hi and end > lo for lo, hi in ranges):
            raise ValueError("overlapping segments")
        ranges.append((pa, end))
        if flags & 1 and pa <= entry < pa + n:
            executable = True
    if not executable:
        raise ValueError("entry outside executable segment")

def layout(stage=None):
    mbr = bytearray((build / "mbr.bin").read_bytes())
    if stage is None:
        stage = (build / "stage2.bin").read_bytes()
    elf = (build / "kernel.elf").read_bytes()
    check_elf(elf)
    if len(mbr) != 512 or mbr[436:] != bytes(74) + b"\x55\xaa":
        raise ValueError("invalid MBR trailer")
    if not 9 < len(stage) <= 16384 or not stage.startswith(b"\xea\x09\x80\0\0MNB2"):
        raise ValueError("invalid stage 2")
    pack_into("<I", mbr, 436, sum(stage))
    chs = b"\xfe\xff\xff"
    pack_into("<B3sB3sII", mbr, 446, 0x80, chs, 14, chs, start, sectors)
    yield 0, mbr
    yield 512, stage
    bpb = bytearray(512)
    bpb[:11] = b"\xeb\x3c\x90MINION  "
    pack_into("<HBHBHHBHHHII", bpb, 11, 512, cluster // 512, 1, 2, 512,
              0, 0xf8, fat_sectors, 63, 255, start, sectors)
    pack_into("<BBBI11s8s", bpb, 36, 128, 0, 41, 0x54424e4d, b"NO NAME    ", b"FAT16   ")
    bpb[62:66] = b"\xfa\xf4\xeb\xfd"
    bpb[510:] = b"\x55\xaa"
    yield volume, bpb
    count = (len(elf) + cluster - 1) // cluster
    chain = pack("<HH", 0xfff8, 0xffff)
    chain += b"".join(pack("<H", n) for n in range(3, count + 2)) + b"\xff\xff"
    yield fat, chain
    yield fat + fat_sectors * 512, chain
    yield root, pack("<11sB12xHHI", b"KERNEL  ELF", 32, 33, 2, len(elf))
    yield data, elf

def check_gap(disk, end):
    left = end - disk.tell()
    if left < 0:
        sys.exit(f"overlap at {end:#x}")
    blank = bytes(min(left, 256 * 1024))
    while left:
        n = min(left, len(blank))
        if disk.read(n) != blank[:n]:
            sys.exit(f"invalid disk padding near {end - left:#x}")
        left -= n

if __name__ == "__main__":
    blocks = list(layout())
    size = (start + sectors) * 512
    if "--check" in sys.argv:
        with image.open("rb") as disk:
            for offset, block in blocks:
                check_gap(disk, offset)
                if disk.read(len(block)) != block:
                    sys.exit(f"image mismatch at {offset:#x}")
            check_gap(disk, size)
            if disk.read(1):
                sys.exit("invalid disk tail")
        print(f"FAT16 LBA {start}, KERNEL.ELF {len(blocks[-1][1])} bytes")
    else:
        with image.open("wb") as disk:
            for offset, block in blocks:
                disk.seek(offset)
                disk.write(block)
            disk.truncate(size)
