#!/usr/bin/env python3
"""Register lists of the three cameras from the stock kernel source -> gust_sensor_tables.h"""
import re, sys
src, out = sys.argv[1:]
def load(f):
    s = open(f'{src}/{f}', errors='ignore').read()
    return re.sub(r'//[^\n]*', '', re.sub(r'/\*.*?\*/', '', s, flags=re.S))
def table(s, name):
    v = [int(x, 16) for x in re.findall(r'0[xX][0-9a-fA-F]+', re.search(name + r'\w*\[\]\s*=\s*\{(.*?)\};', s, re.S)[1])]
    assert len(v) % 2 == 0, name
    return list(zip(v[::2], v[1::2]))
def func(s, name):
    b = s[re.search(r'void ' + name + r'\(void\)\s*\{', s).end():]; b = b[:b.index('\n}')]
    r = []
    for m in re.finditer(r'write_cmos_sensor\s*\(\s*(0x\w+)\s*,\s*(0x\w+)\s*\)|m[Dd][Ee][Ll][Aa][Yy]\s*\((\d+)\)', b):
        r.append((0xffff, int(m[3])) if m[3] else (int(m[1], 16), int(m[2], 16)))
    return r
k, o, c = load('s5kjns_sunny_main_ii_mipi_raw.c'), load('ov8856_aac_front_imipiraw_Sensor.c'), load('sc202cs_sunny_marco_i_mipi_raw_Sensor.c')
def nostream(t): return [x for x in t if x[0] != 0x0100]
def ov(t):
    t = nostream(t); i = [a for a, _ in t]
    return t[:i.index(0x0103) + 1] + [(0xffff, 5)] + t[i.index(0x0103) + 1:] if 0x0103 in i else t
def whole(t):
    """The binned video mode (1920x1080 from the middle) with the whole sensor: 2040x1536, the same view as a photo.
    Longer lines, or the sensor reads faster than its link sends (same numbers as in s5k_modes)."""
    new = {0x0340: 3396, 0x0342: 5888, 0x0344: 0, 0x0346: 0, 0x0348: 0x1fff, 0x034a: 0x181f, 0x034c: 2040, 0x034e: 1536}
    assert all(sum(a == k for a, _ in t) == 1 for k in new)
    return [(a, new.get(a, v)) for a, v in t]
T = {
    's5k_half': whole(table(k, 'addr_data_pair_slim_video')),
    's5k_init': func(k, 'sensor_init') + table(k, 'addr_data_pair_init'), 's5k_full': table(k, 'addr_data_pair_preview'), 's5k_1080': table(k, 'addr_data_pair_slim_video'),
    'ov_init': ov(table(o, 'addr_data_pair_init')), 'ov_full': nostream(table(o, 'addr_data_pair_capture_30fps')), 'ov_half': nostream(table(o, 'addr_data_pair_preview')),
    'sc_init': nostream(func(c, 'sensor_init')),
}
with open(out, 'w') as f:
    f.write('/* made by mk-tables.py, do not edit */\n')
    for n, t in T.items():
        print(n, len(t), [hex(x) for x in t[0]], [hex(x) for x in t[-1]])
        f.write(f'static const struct reg {n}[] = {{\n' + ''.join('\t{ 0x%04x, 0x%02x },\n' % x for x in t) + '};\n')
