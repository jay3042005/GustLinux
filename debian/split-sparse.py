#!/usr/bin/env python3
"""Split a raw image into Android sparse files that lk takes one by one: split-sparse.py raw outdir
Zero blocks are written as fills, so nothing of the old file system stays inside the image."""
import glob, hashlib, os, struct, sys
B, LIMIT = 4096, 100 << 20
raw, out = sys.argv[1:]; os.makedirs(out, exist_ok=True)
for f in glob.glob(out + '/part*.simg'): os.remove(f)
total = os.path.getsize(raw) // B; ZERO = bytes(1 << 20)
def emit(n, start, end, chunks):
    c = ([(0xCAC3, start, b'')] if start else []) + chunks + ([(0xCAC3, total - end, b'')] if end < total else [])
    with open(f'{out}/part{n:03}.simg', 'wb') as f:
        f.write(struct.pack('<IHHHHIIII', 0xED26FF3A, 1, 0, 28, 12, B, total, len(c), 0))
        for t, blocks, d in c: f.write(struct.pack('<HHII', t, 0, blocks, 12 + len(d))); f.write(d)
h = hashlib.sha256(); n = start = pos = size = 0; chunks = []
with open(raw, 'rb') as f:
    while d := f.read(1 << 20):
        h.update(d); b = len(d) // B
        new = (0xCAC2, b, bytes(4)) if d == ZERO[:len(d)] else (0xCAC1, b, d)
        if size + len(new[2]) > LIMIT: emit(n, start, pos, chunks); n += 1; start = pos; chunks = []; size = 0
        if new[0] == 0xCAC2 and chunks and chunks[-1][0] == 0xCAC2: chunks[-1] = (0xCAC2, chunks[-1][1] + b, bytes(4))
        else: chunks.append(new); size += len(new[2])
        pos += b
emit(n, start, pos, chunks)
# Rebuild from the files and compare.
g = hashlib.sha256(); at = 0
for p in sorted(glob.glob(out + '/part*.simg')):
    with open(p, 'rb') as f:
        m = struct.unpack('<IHHHHIIII', f.read(28)); blk = 0; assert m[6] == total
        for _ in range(m[7]):
            t, _, k, s = struct.unpack('<HHII', f.read(12)); d = f.read(s - 12)
            if t != 0xCAC3:
                assert blk == at
                if t == 0xCAC1: g.update(d)
                else:
                    for _ in range(k // 256): g.update(ZERO)
                    g.update(ZERO[:k % 256 * B])
                at += k
            blk += k
        assert blk == total and not f.read(1)
assert at == total and g.digest() == h.digest()
print(n + 1, 'files, rebuilt image identical', h.hexdigest()[:16])
