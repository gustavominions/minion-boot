from pathlib import Path

def encode(lines):
    width = max(map(len, lines))
    if not width or width * 5 > 320 or len(lines) * 9 > 120:
        raise ValueError("art exceeds the VGA panel")
    glyphs = bytearray([width, len(lines)])
    for y, line in enumerate(lines, 1):
        for x, char in enumerate(line, 1):
            mask = ord(char) - 0x2800
            if not 0 <= mask <= 255:
                raise ValueError(f"{y}:{x}: invalid U+{ord(char):04X}")
            glyphs.append(mask)
        glyphs.extend(bytes(width - len(line)))
    return glyphs

if __name__ == "__main__":
    art = Path("assets/minion.braille.txt").read_text(encoding="utf8")
    Path("build/minion.bin").write_bytes(encode(art.splitlines()))
