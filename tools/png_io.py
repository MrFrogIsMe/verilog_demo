"""Minimal PNG read/write with only the standard library (no Pillow needed).

read_png(path)  -> (width, height, rows) where rows[y][x] = (r, g, b, a), 8-bit each.
                   Handles 8-bit grayscale, RGB, RGBA, gray+alpha and palette images,
                   non-interlaced (what Piskel and most editors export).
write_png(path, width, height, rows)  rows[y][x] = (r, g, b), 8-bit each.
"""
import struct
import zlib


def _chunk(tag, data):
    return struct.pack('>I', len(data)) + tag + data + struct.pack('>I', zlib.crc32(tag + data) & 0xffffffff)


def write_png(path, width, height, rows):
    raw = b''.join(b'\x00' + bytes(c for px in row for c in px) for row in rows)
    with open(path, 'wb') as f:
        f.write(b'\x89PNG\r\n\x1a\n'
                + _chunk(b'IHDR', struct.pack('>IIBBBBB', width, height, 8, 2, 0, 0, 0))
                + _chunk(b'IDAT', zlib.compress(raw, 9))
                + _chunk(b'IEND', b''))


def _paeth(a, b, c):
    p = a + b - c
    pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
    if pa <= pb and pa <= pc:
        return a
    return b if pb <= pc else c


def read_png(path):
    data = open(path, 'rb').read()
    if data[:8] != b'\x89PNG\r\n\x1a\n':
        raise ValueError(f'{path}: not a PNG file')
    pos, idat, plte, trns = 8, b'', None, None
    w = h = depth = ctype = interlace = 0
    while pos < len(data):
        length, tag = struct.unpack('>I4s', data[pos:pos + 8])
        body = data[pos + 8:pos + 8 + length]
        pos += 12 + length
        if tag == b'IHDR':
            w, h, depth, ctype, _, _, interlace = struct.unpack('>IIBBBBB', body)
        elif tag == b'PLTE':
            plte = [tuple(body[i:i + 3]) for i in range(0, len(body), 3)]
        elif tag == b'tRNS':
            trns = body
        elif tag == b'IDAT':
            idat += body
        elif tag == b'IEND':
            break
    if depth != 8 or interlace != 0:
        raise ValueError(f'{path}: only 8-bit, non-interlaced PNG is supported (got depth {depth})')
    if ctype == 3 and plte is None:
        raise ValueError(f'{path}: palette image without a PLTE chunk')
    plte = plte or []
    channels = {0: 1, 2: 3, 3: 1, 4: 2, 6: 4}[ctype]
    stride = w * channels
    raw = zlib.decompress(idat)
    rows, prev, i = [], bytearray(stride), 0
    for _ in range(h):
        ftype, line = raw[i], bytearray(raw[i + 1:i + 1 + stride])
        i += 1 + stride
        for x in range(stride):
            a = line[x - channels] if x >= channels else 0
            b = prev[x]
            c = prev[x - channels] if x >= channels else 0
            line[x] = (line[x] + (0, a, b, (a + b) // 2, _paeth(a, b, c))[ftype]) & 0xff
        prev = line
        px = []
        for x in range(w):
            p = line[x * channels:(x + 1) * channels]
            if ctype == 0:
                px.append((p[0], p[0], p[0], 255))
            elif ctype == 2:
                px.append((p[0], p[1], p[2], 255))
            elif ctype == 3:
                alpha = trns[p[0]] if trns and p[0] < len(trns) else 255
                px.append(plte[p[0]] + (alpha,))
            elif ctype == 4:
                px.append((p[0], p[0], p[0], p[1]))
            else:
                px.append(tuple(p))
        rows.append(px)
    return w, h, rows
