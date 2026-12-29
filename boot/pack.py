#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
"""Pack the Gust release for the tested 2048-byte-page Android v2 boot chain."""
import argparse
import gzip
import hashlib
from pathlib import Path
import struct
import tarfile

PAGE = 2048
TABLE_SHA256 = '1272e1081e945f90a48a1b595a8ab412c48e25d35a455464e8490996f6f32279'
RELEASE = '7.4.0-rc7-next-20261215mt6768-gust.1'


def pad(data, alignment=PAGE):
    return data + bytes(-len(data) % alignment)


def entry(number, name, mode, data=b'', device=(0, 0)):
    name = name.encode() + b'\0'
    fields = (number, mode, 0, 0, 1, 0, len(data), 0, 0, *device, len(name), 0)
    return pad(b'070701' + b''.join(b'%08x' % n for n in fields) + name, 4) + pad(data, 4)


def board_table(image):
    if image.startswith(b'ANDROID!'):
        kernel, _, ramdisk, _, second, _, _, page, version = struct.unpack_from('<9I', image, 8)
        if (page, version, second) != (PAGE, 2, 0) or struct.unpack_from('<I', image, 1632)[0]:
            raise ValueError('Expected the reference v2 layout without second stage or recovery overlay')
        start = PAGE + sum((n + PAGE - 1) // PAGE * PAGE for n in (kernel, ramdisk))
        image = image[start:start + struct.unpack_from('<I', image, 1648)[0]]
    if hashlib.sha256(image).hexdigest() != TABLE_SHA256:
        raise ValueError('Bootloader DTB table differs from the reference; do not flash')
    return image


def pack(kernel, board, init, power):
    raw = gzip.decompress(kernel)
    if raw[56:60] != b'ARM\x64' or len(raw) >= 0x7c00000 or b'Linux version ' + RELEASE.encode() + b' ' not in raw:
        raise ValueError('Wrong ARM64 kernel or load size')
    if init[:6] != b'\x7fELF\x02\x01' or init[18:20] != b'\xb7\0' or b'vermagic=' + RELEASE.encode() + b' ' not in power:
        raise ValueError('Wrong init architecture or power module')
    archive = b''.join([entry(1, 'dev', 0o40755), entry(2, 'sys', 0o40755),
                        entry(3, 'new', 0o40755), entry(4, 'dev/console', 0o20600, device=(5, 1)),
                        entry(5, 'init', 0o100755, init), entry(6, 'gust_poweroff.ko', 0o100644, power),
                        entry(7, 'TRAILER!!!', 0)])
    ramdisk = gzip.compress(pad(archive, 512), mtime=0)
    header = bytearray(PAGE)
    struct.pack_into('<8s10I', header, 0, b'ANDROID!', len(kernel), 0x40080000,
                     len(ramdisk), 0x47c80000, 0, 0, 0x4bc80000, PAGE, 2, 0x1800018a)
    cmdline = b'bootopt=64S3,32N2,64N2 buildvariant=user'
    header[64:64+len(cmdline)] = cmdline
    struct.pack_into('<IQIIQ', header, 1632, 0, 0, 1660, len(board), 0x4bc80000)
    # Android v2 image ID includes the empty second and recovery_dtbo sections.
    ident = hashlib.sha1()
    for part in (kernel, ramdisk, b'', b'', board):
        ident.update(part)
        ident.update(struct.pack('<I', len(part)))
    header[576:596] = ident.digest()
    image = bytes(header) + pad(kernel) + pad(ramdisk) + pad(board)
    if len(image) > 64 << 20:
        raise ValueError('Exceeds the reference boot partition')
    return image


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('assets', type=Path, help='directory with Image.gz and modules.tar.gz')
    parser.add_argument('board', type=Path, help='your original v2 boot image or its DTB table')
    parser.add_argument('init', type=Path)
    parser.add_argument('output', type=Path)
    args = parser.parse_args()
    table = board_table(args.board.read_bytes())
    with tarfile.open(args.assets / 'modules.tar.gz', 'r:gz') as tar:
        module = tar.extractfile(f'lib/modules/{RELEASE}/extra/gust_poweroff.ko').read()
    result = pack((args.assets / 'Image.gz').read_bytes(), table, args.init.read_bytes(), module)
    with args.output.open('xb') as output:
        output.write(result)
    print(hashlib.sha256(result).hexdigest(), args.output)
