from io import BytesIO
import subprocess
import tempfile
import time
import unittest
from pathlib import Path
from struct import pack, unpack_from

from tools import image
from tools.braille import encode

bpb = image.volume
fat = image.fat
root = image.root
elf = image.data
ph = elf + 52
running = "MINION KERNEL RUNNING"

def usable_kib(trace):
    return int(trace.split("USABLE ")[1].split()[0])

class Boot(unittest.TestCase):
    def boot(self, expected, changes=(), ram=64, screen=False, second=False, stage=None, staged=None):
        with tempfile.TemporaryDirectory(dir="build") as tmp:
            disk = Path(tmp, "disk.img")
            log = Path(tmp, "debug")
            with disk.open("wb") as f:
                for offset, block in image.layout(stage):
                    f.seek(offset)
                    f.write(block)
                f.truncate(image.image.stat().st_size)
                for offset, block in changes:
                    f.seek(offset)
                    f.write(block)
            cmd = ["qemu-system-i386", "-display", "none", "-no-reboot",
                   "-cpu", "qemu32", "-m", str(ram), "-monitor", "stdio",
                   "-debugcon", f"file:{log}"]
            if second:
                first = Path(tmp, "first.img")
                subprocess.run(["nasm", "-f", "bin", "tests/second.asm", "-o", first], check=True)
                cmd.extend(["-drive", f"file={first},format=raw,if=ide,snapshot=on"])
            cmd.extend(["-drive", f"file={disk},format=raw,if=ide,snapshot=on"])
            with subprocess.Popen(cmd, stdin=subprocess.PIPE, stdout=subprocess.PIPE) as vm:
                try:
                    deadline = time.monotonic() + 6
                    while time.monotonic() < deadline and vm.poll() is None:
                        if log.exists() and expected in log.read_text():
                            break
                        time.sleep(.025)
                    dump = Path(tmp, "info").as_posix()
                    commands = f"pmemsave 0x5700 96 {dump}\ninfo registers\nquit\n"
                    if screen or expected == "VGA":
                        commands = f"pmemsave 0xa0000 65536 {dump}.vga\n" + commands
                    if staged is not None:
                        commands = f"pmemsave 0x20000 {len(staged)} {dump}.elf\n" + commands
                    output, _ = vm.communicate(commands.encode(), timeout=3)
                finally:
                    if vm.poll() is None:
                        vm.kill()
            trace = log.read_text()
            self.assertIn(expected, trace)
            self.assertIn(b"HLT=1", output)
            if expected != running:
                self.assertNotIn(running, trace)
            if expected == "VGA":
                pixels = bytearray(65536)
                pixels[0] = pixels[319] = pixels[199 * 320] = 1
                pixels[63678:63680] = pixels[63998:64000] = bytes([2, 2])
                self.assertEqual(Path(dump + ".vga").read_bytes(), pixels)
            elif screen:
                self.check_art(Path(dump + ".vga").read_bytes())
            if staged is not None:
                self.assertTrue(Path(dump + ".elf").read_bytes() == staged, "staged ELF mismatch")
            return Path(dump).read_bytes(), trace

    def check_art(self, vram):
        lines = Path("assets/minion.braille.txt").read_text(encoding="utf8").splitlines()
        top = (200 - len(lines) * 9) // 2
        left = (320 - max(map(len, lines)) * 5) // 2
        expected = set()
        for row, line in enumerate(lines):
            for col, cell in enumerate(line):
                for y, pair in enumerate(((1, 8), (2, 16), (4, 32), (64, 128))):
                    for x, bit in enumerate(pair):
                        if ord(cell) & bit:
                            pos = (top + row * 9 + y * 2) * 320 + left + col * 5 + x * 3
                            expected.update((pos, pos + 1, pos + 320, pos + 321))
        lit = {i for i in range(50 * 320, 150 * 320) if vram[i]}
        self.assertEqual(lit, expected)
        for x in range(92, 232, 20):
            self.assertEqual(vram[44 * 320 + x:44 * 320 + x + 16], bytes([3]) * 16)

    def test_image(self):
        with image.image.open("rb") as disk:
            mbr = disk.read(512)
            self.assertEqual(mbr[510:], b"\x55\xaa")
            self.assertEqual(mbr[446], 0x80)
            self.assertEqual(mbr[450], 14)
            self.assertEqual(unpack_from("<II", mbr, 454), (2048, 131072))
            stage = disk.read(16384)
            self.assertEqual(stage, Path("build/stage2.bin").read_bytes().ljust(16384, b"\0"))
            self.assertEqual(sum(stage), unpack_from("<I", mbr, 436)[0])
            disk.seek(2048 * 512)
            volume = disk.read(512)
            self.assertEqual(unpack_from("<II", volume, 28), (2048, 131072))
            reserved, copies, entries = unpack_from("<HBH", volume, 14)
            sectors = unpack_from("<H", volume, 22)[0]
            disk.seek((2048 + reserved + copies * sectors) * 512)
            self.assertEqual(disk.read(11), b"KERNEL  ELF")
            self.assertEqual(entries, 512)
            self.assertEqual(disk.seek(0, 2), 65 * 1024 * 1024)

    def test_handoff(self):
        for ram in (8, 64, 256):
            with self.subTest(ram=ram):
                info, trace = self.boot(running, ram=ram, screen=ram == 64)
                self.assertEqual(unpack_from("<4sHHBBHIII", info),
                                 (b"MNBT", 1, 96, 128, 1, 15, 2048, 131072, 0x100000))
                self.assertEqual(unpack_from("<I", info, 32), (0x5000,))
                self.assertEqual(unpack_from("<HHHHB", info, 38), (24, 19, 320, 200, 8))
                self.assertEqual(unpack_from("<III", info, 48), (0xa0000, 320, 1))
                self.assertEqual(unpack_from("<I", info, 84)[0], Path("build/kernel.elf").stat().st_size)
                self.assertIn("KERNEL LOADED", trace)

    def test_second_drive(self):
        info, trace = self.boot(running, second=True)
        self.assertEqual(info[8], 0x81)
        self.assertIn("DISK 81", trace)

    def test_idt(self):
        kernel = Path("build/kernel.elf").read_bytes()
        entry, table = unpack_from("<II", kernel, 24)
        offset, address = unpack_from("<II", kernel, table + 4)
        start = elf + offset + entry - address
        for code in (b"\xcc", b"\x0f\x0b", b"\x66\xb8\x18\x00\x8e\xd8",
                     b"\x31\xc0\x8e\xd8\x8e\xc0\xfd\xcc"):
            with self.subTest(code=code):
                _, trace = self.boot("E601 CPU EXCEPTION", [(start, code)])
                self.assertIn("KERNEL LOADED", trace)
        self.boot("E602 KERNEL RETURNED", [(start, b"\xc3")])

    def test_fragmented(self):
        kernel = Path("build/kernel.elf").read_bytes()
        chunk = image.cluster
        self.boot(running, [
            (fat + 4, pack("<HH", 300, 0)),
            (fat + 600, pack("<H", 4)),
            (elf + 298 * chunk, kernel[chunk:2 * chunk]),
            (elf + chunk, bytes(chunk)),
            (root, b"A" * 11 + b"\x0f" + bytes(20)),
            (root + 32, pack("<11sB14xHI", b"KERNEL  ELF", 32, 2, len(kernel))),
        ], staged=kernel)

    def test_batches(self):
        kernel = Path("build/kernel.elf").read_bytes()
        chunk = image.cluster
        with tempfile.TemporaryDirectory(dir="build") as tmp:
            binary = Path(tmp, "stage.bin")
            subprocess.run(["nasm", "-f", "bin", "-DTRACE_READS", "-p", "tests/bios.inc",
                            "boot/stage2.asm", "-o", binary], check=True)
            stage = binary.read_bytes()
        _, trace = self.boot(running, stage=stage, staged=kernel)
        self.assertEqual(trace.count("#"), 3 + (len(kernel) + 16383) // 16384)
        for size in (65537, 0x60000):
            with self.subTest(size=size):
                payload = kernel + bytes(i % 251 for i in range(size - len(kernel)))
                count = (size + chunk - 1) // chunk
                chain = [2, *range(250, 249 + count)]
                changes = [(root + 28, pack("<I", size))]
                for i, cluster in enumerate(chain):
                    link = chain[i+1] if i+1 < count else 0xffff
                    changes.append((fat + 2 * cluster, pack("<H", link)))
                    block = payload[i*chunk:(i+1)*chunk]
                    changes.append((elf + (cluster - 2) * chunk, block.ljust(chunk, b"\xa5")))
                self.boot(running, changes, stage=stage, staged=payload)

    def test_padding(self):
        for pos in (0, 262143, 262144, 262145):
            disk = BytesIO(bytes(pos) + b"\x01" + bytes(262145 - pos))
            with self.assertRaises(SystemExit):
                image.check_gap(disk, 262146)

    def test_single_cluster(self):
        code = b"".join(bytes((0xb0, c, 0xe6, 0xe9)) for c in b"TINY") + b"\xf4\xeb\xfd"
        header = bytearray(Path("build/kernel.elf").read_bytes()[:84])
        header[44:46] = pack("<H", 1)
        header[52:] = pack("<8I", 1, 84, 0x100000, 0x100000, len(code), len(code), 5, 1)
        self.boot("TINY", [(elf, header + code), (fat + 4, b"\xff\xff"),
                           (root + 28, pack("<I", 84 + len(code)))])

    def test_firmware(self):
        _, base = self.boot(running)
        for mode, expected in [
            ("NO_EDD", "E001"), ("SHORT_READ", "E002"),
            ("SHORT_READ", "E103"), ("RESERVE=0xc200", running),
            ("RETRY", running), ("CLOBBER", running),
            ("LOW_EBDA", running), ("NO_STACK", "E301"),
            ("VGA=16", "VGA"), ("VGA=32", "VGA"),
            ("RESERVE=0x21000", "E301"), ("RESERVE=0x100800", "E504"),
            ("RESERVE=0x103000", "E504"), ("RESERVE=0x200000", running),
            ("DUPLICATE", running), ("MAP_WRAP", "E301"),
            ("MAP20", running), ("MAP24", running), ("MAP_LOOP", "E302"),
            ("DIRTY_BSS", running), ("NO_RAM", "E301"), ("NO_CPUID", running),
            ("A20_OFF", running), ("STUCK_A20", "E402"),
        ]:
            with self.subTest(mode=mode), tempfile.TemporaryDirectory(dir="build") as tmp:
                mbr = expected in ("E001", "E002")
                source = "boot/mbr.asm" if mbr else "boot/stage2.asm"
                binary = Path(tmp, "test.bin")
                args = ["nasm", "-f", "bin", "-D" + mode]
                if mode == "STUCK_A20":
                    args.append("-DA20_OFF")
                subprocess.run([*args, "-p", "tests/bios.inc", source, "-o", binary], check=True)
                patch = binary.read_bytes()
                if mbr:
                    info, trace = self.boot(expected, [(0, patch[:436])])
                else:
                    info, trace = self.boot(expected, stage=patch)
                if mode == "RESERVE=0x200000":
                    self.assertEqual(usable_kib(trace), usable_kib(base) - 4)
                if mode == "DUPLICATE":
                    self.assertEqual(usable_kib(trace), usable_kib(base))
                if mode == "NO_CPUID":
                    self.assertEqual(info[56:84], bytes(28))
                    self.assertIn("UNKNOWN", trace)

    def test_disk_errors(self):
        for code, offset, patch in [
            ("S1-E03", 513, bytes(4)),
            ("S1-E03", 1024, bytes(256)),
            ("S1-E03", 517, bytes(4)),
            ("E101", 446, b"\0"),
            ("E101", 462, b"\x80"),
            ("E101", 454, pack("<I", 32)),
            ("E101", 454, pack("<I", 0xfffffff0)),
            ("E102", 450, b"\x0c"),
            ("E103", 454, pack("<I", 200000)),
            ("E201", bpb + 11, pack("<H", 4096)),
            ("E201", bpb + 13, b"\x03"),
            ("E201", bpb + 14, bytes(2)),
            ("E201", bpb + 16, bytes(1)),
            ("E201", bpb + 17, bytes(2)),
            ("E201", bpb + 19, pack("<H", 32000)),
            ("E201", bpb + 22, pack("<H", 1)),
            ("E201", bpb + 28, bytes(4)),
            ("E201", bpb + 32, pack("<I", 131073)),
            ("E202", bpb + 13, b"\x40"),
            ("E203", root, b"\0"),
            ("E203", root, b"\xe5"),
            ("E203", root + 11, b"\x10"),
            ("E204", root + 20, b"\x01"),
            ("E204", root + 26, pack("<H", 32700)),
            ("E204", root + 28, bytes(4)),
            ("E205", root + 28, pack("<I", 0x60001)),
            *(("E204", fat + 4, pack("<H", n)) for n in (0, 1, 2, 0xfff7, 0xffff)),
        ]:
            with self.subTest(code=code, offset=offset, patch=patch):
                self.boot(code, [(offset, patch)])

    def test_bad_elf(self):
        for code, offset, patch in [
            ("E501", elf, bytes(4)),
            ("E502", elf + 4, b"\x02"),
            ("E502", elf + 5, b"\x02"),
            ("E502", elf + 16, b"\x03"),
            ("E502", elf + 18, b"\x3e"),
            ("E502", ph + 8, pack("<I", 0x101000)),
            ("E502", ph, b"\x02"),
            ("E502", ph, b"\x03"),
            ("E503", elf + 28, bytes(4)),
            ("E503", elf + 44, bytes(2)),
            ("E503", elf + 28, pack("<I", 0xfffffff0)),
            ("E503", elf + 44, b"\x11"),
            ("E503", ph + 16, pack("<I", 0x2000)),
            ("E503", ph + 4, pack("<I", 0xfffff000)),
            ("E503", ph + 28, pack("<I", 3)),
            ("E503", ph + 4, pack("<I", 0x1001)),
            ("E504", ph + 8, pack("<II", 0xffffff00, 0xffffff00)),
            ("E504", ph + 8, pack("<II", 0x8000, 0x8000)),
            ("E504", ph + 8, pack("<II", 0x8000000, 0x8000000)),
            ("E505", ph + 40, pack("<II", 0x100000, 0x100000)),
            ("E506", ph + 16, bytes(4)),
            ("E506", ph + 24, pack("<I", 4)),
            ("E506", elf + 24, pack("<I", 0x102000)),
        ]:
            with self.subTest(code=code, offset=offset):
                self.boot(code, [(offset, patch)])

    def test_braille(self):
        self.assertEqual(encode(["⠀⣿", "⠁"]), bytes([2, 2, 0, 255, 1, 0]))
        with self.assertRaisesRegex(ValueError, "1:2"):
            encode(["⠀ "])
