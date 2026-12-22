"""Create Finder layout, then bind its image alias to the finished HFS+ volume."""
import plistlib
import re
import struct
import sys
from pathlib import Path


def pack(fmt, *values):
    return struct.pack('>' + fmt, *values)


def num(n):
    return pack('I', n)


def utf(s):
    return s.encode('utf-16be')


def tag(n, b):
    return pack('hH', n, len(b)) + b + bytes(len(b) % 2)


def alias(created, parent, cnid, modified):
    """Build a Finder alias for the hidden background on the mounted disk."""
    path = b'/.background/background.png'
    a = pack('4sHHH28pI2shI64pII4s4shhIh10s', b'', 0, 2, 0, b'Veyl', created, b'H+', 5, parent, b'background.png', cnid, modified, b'PNGf', b'????', -1, -1, 0, 0, b'')
    a += tag(0, b'.background') + tag(1, num(parent)) + tag(2, b'Veyl:.background:background.png')
    for t, s in [(14, 'background.png'), (15, 'Veyl')]:
        a += tag(t, pack('H', len(s)) + utf(s))
    a += tag(18, path) + tag(19, b'/Volumes/Veyl') + tag(-1, b'')
    return a[:4] + pack('H', len(a)) + a[6:]


def store(ref):
    """Place the app and Applications link on opposite sides of the arrow."""
    window = dict(
        WindowBounds='{{170, 110}, {660, 422}}',
        ShowSidebar=False,
        ShowToolbar=False,
        ShowStatusBar=False,
        ShowPathbar=False,
        ShowTabView=False,
        ContainerShowSidebar=False,
        SidebarWidth=0,
    )
    icons = dict(
        viewOptionsVersion=1,
        backgroundType=2,
        backgroundImageAlias=ref,
        backgroundColorRed=0.15,
        backgroundColorGreen=0.15,
        backgroundColorBlue=0.15,
        gridOffsetX=0.0,
        gridOffsetY=0.0,
        gridSpacing=100.0,
        arrangeBy='none',
        showIconPreview=True,
        showItemInfo=False,
        labelOnBottom=True,
        textSize=13.0,
        iconSize=96.0,
        scrollPositionX=0.0,
        scrollPositionY=0.0,
    )
    entries = []

    def entry(name, key, value, kind='blob'):
        entries.append(num(len(name)) + utf(name) + (key + kind).encode() + (num(len(value)) if kind == 'blob' else b'') + value)
    for key, val in [('bwsp', window), ('icvp', icons)]:
        entry('.', key, plistlib.dumps(val, fmt=plistlib.FMT_BINARY))
    entry('.', 'vSrn', num(1), 'long')
    entry('.', 'vstl', b'icnv', 'type')
    for name, x in [('Applications', 490), ('Veyl.app', 170)]:
        entry(name, 'Iloc', pack('IIII', x, 217, 4294967295, 4294901760))
    # A single DSDB leaf is enough for the two icons and the window settings.
    buf = bytearray(8196)

    def write(at, data):
        buf[at:at + len(data)] = data
    write(0, pack('I4sIII', 1, b'Bud1', 2048, 2048, 2048))
    write(68, pack('IIIII', 2, 0, len(entries), 1, 4096))
    write(2052, pack('IIIII', 3, 0, 2048 + 11, 64 + 5, 4096 + 12))
    root = num(1) + b'\x04DSDB' + num(1)
    for i in range(32):
        free = [32, 96] if i == 5 else [1 << i] if 7 <= i <= 10 or i >= 13 else []
        root += num(len(free)) + b''.join(map(num, free))
    write(2052 + 1032, root)
    node = num(0) + num(len(entries)) + b''.join(entries)
    if len(node) >= 4096:
        raise ValueError("Finder layout exceeds one leaf")
    write(4100, node)
    return buf



def apply_layout(file):
    # The final catalog IDs exist only after hdiutil creates the HFS+ image.
    placeholder = store(alias(0, 0, 0, 0))
    if file.name == ".DS_Store":
        file.write_bytes(placeholder)
        return

    raw = file.read_bytes()

    def read(offset):
        return struct.unpack_from(">I", raw, offset)[0]

    for index in range(1, read(516) + 1):
        offset = index * 512
        if raw[offset + 48:offset + 58] == b"Apple_HFS\x00":
            volume = read(offset + 8) * 512 + 1024
            break
    else:
        raise ValueError("Missing HFS partition")
    if raw[volume:volume + 2] != b"H+":
        raise ValueError("Expected an HFS+ volume")

    name = utf("background.png")
    for match in re.finditer(re.escape(name), raw):
        start, end = match.span()
        if raw[end:end + 2] != pack("H", 2) or raw[start - 2:start] != pack("H", len(name) // 2):
            continue
        parent, catalog_id = read(start - 6), read(end + 8)
        if catalog_id >= 16 and parent >= 16:
            break
    else:
        raise ValueError("No background catalog entry")

    layout = store(alias(read(volume + 16), parent, catalog_id, read(end + 12)))
    if raw.count(placeholder) != 1 or len(layout) != len(placeholder):
        raise ValueError("Cannot replace the Finder layout in place")
    file.write_bytes(raw.replace(placeholder, layout))


if __name__ == "__main__":
    apply_layout(Path(sys.argv[1]))
