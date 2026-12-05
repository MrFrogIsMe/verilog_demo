"""Convert snap_dino text dumps (rows of 3-digit hex RGB444 pixels) to PNG. Usage: ppm_to_png.py NAME..."""
import sys, zlib, struct
def png(src, dst, scale=1):
    rows = [l.strip() for l in open(src) if l.strip()]
    raw = b''
    for l in rows:
        px = b''.join(bytes(int(l[i+k], 16) * 17 for k in range(3)) for i in range(0, len(l), 3))
        raw += b'\x00' + px
    w, h = len(rows[0]) // 3, len(rows)
    chunk = lambda t, d: struct.pack('>I', len(d)) + t + d + struct.pack('>I', zlib.crc32(t + d) & 0xffffffff)
    open(dst, 'wb').write(b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 2, 0, 0, 0))
                          + chunk(b'IDAT', zlib.compress(raw)) + chunk(b'IEND', b''))
for n in sys.argv[1:]:
    png(f'{n}.txt', f'{n}.png')
