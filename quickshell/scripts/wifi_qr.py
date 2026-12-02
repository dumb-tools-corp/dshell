#!/usr/bin/env python3
"""
Generate a scannable ISO/IEC 18004 Wi-Fi QR code (SVG data URI) from NetworkManager
with zero external Python or binary dependencies (supports QR Versions 1-6, ECC-L).

Usage:
  wifi_qr.py [connection_name]
Outputs JSON:
  {"ok": true, "ssid": "...", "security": "WPA", "password": "...", "svgUri": "data:image/svg+xml;utf8,..."}
"""
import json
import re
import subprocess
import sys
import urllib.parse

# ---- Minimal ISO 18004 QR Code Encoder (Byte Mode, ECC Level L, Versions 1..9) ----
# (version, total_codewords, data_codewords, ec_codewords_per_block, blocks, align_coords)
QR_VERSIONS = [
    (1, 26,  19,  7,  1, []),
    (2, 44,  34,  10, 1, [6, 18]),
    (3, 70,  55,  15, 1, [6, 22]),
    (4, 100, 80,  20, 1, [6, 26]),
    (5, 134, 108, 26, 1, [6, 30]),
    (6, 172, 136, 18, 2, [6, 34]),
    (7, 196, 156, 20, 2, [6, 22, 38]),
    (8, 242, 194, 24, 2, [6, 24, 42]),
    (9, 292, 232, 30, 2, [6, 26, 46]),
]


def version_info_bits(ver: int) -> int:
    """Compute 18-bit BCH(18, 6) version information string for QR versions >= 7."""
    rem = ver << 12
    for bit in range(17, 11, -1):
        if rem & (1 << bit):
            rem ^= 0x1F25 << (bit - 12)
    return (ver << 12) | rem

GF_EXP = [0] * 512
GF_LOG = [0] * 256
_x = 1
for _i in range(255):
    GF_EXP[_i] = _x
    GF_LOG[_x] = _i
    _x <<= 1
    if _x & 0x100:
        _x ^= 0x11D
for _i in range(255, 512):
    GF_EXP[_i] = GF_EXP[_i - 255]


def gf_mul(a: int, b: int) -> int:
    if a == 0 or b == 0:
        return 0
    return GF_EXP[GF_LOG[a] + GF_LOG[b]]


def rs_generator(degree: int):
    g = [1]
    for i in range(degree):
        ng = [0] * (len(g) + 1)
        root = GF_EXP[i]
        for j, coeff in enumerate(g):
            ng[j] ^= coeff
            ng[j + 1] ^= gf_mul(coeff, root)
        g = ng
    return g


def rs_remainder(data, ec_len: int):
    gen = rs_generator(ec_len)
    res = [0] * ec_len
    for b in data:
        factor = b ^ res[0]
        res = res[1:] + [0]
        for j in range(ec_len):
            res[j] ^= gf_mul(gen[j + 1], factor)
    return res


def encode_qr_matrix(payload: str):
    raw = payload.encode("utf-8")
    spec = None
    for s in QR_VERSIONS:
        # 4-bit mode (0100) + 8-bit length + 8*N data bits <= data_codewords*8
        if len(raw) + 2 <= s[2]:
            spec = s
            break
    if spec is None:
        raise ValueError(f"Wi-Fi QR payload too long ({len(raw)} bytes; max {QR_VERSIONS[-1][2] - 2} bytes)")

    ver, _total_cw, data_cw, ec_cw, blocks, align = spec
    size = 17 + 4 * ver

    # Bit stream: Byte mode (0100), 8-bit count, bytes, terminator, pad bytes
    bits = []
    def push_bits(val, n):
        for sh in range(n - 1, -1, -1):
            bits.append((val >> sh) & 1)

    push_bits(0b0100, 4)
    push_bits(len(raw), 8)
    for b in raw:
        push_bits(b, 8)
    max_bits = data_cw * 8
    push_bits(0, min(4, max_bits - len(bits)))
    while len(bits) % 8 != 0:
        bits.append(0)
    codewords = []
    for i in range(0, len(bits), 8):
        v = 0
        for j in range(8):
            v = (v << 1) | bits[i + j]
        codewords.append(v)
    pad_seq = [0xEC, 0x11]
    pi = 0
    while len(codewords) < data_cw:
        codewords.append(pad_seq[pi & 1])
        pi += 1

    # Split into RS blocks & interleave
    blk_len = data_cw // blocks
    d_blocks, e_blocks = [], []
    for b in range(blocks):
        chunk = codewords[b * blk_len:(b + 1) * blk_len]
        d_blocks.append(chunk)
        e_blocks.append(rs_remainder(chunk, ec_cw))
    final_cw = []
    for i in range(blk_len):
        for b in range(blocks):
            final_cw.append(d_blocks[b][i])
    for i in range(ec_cw):
        for b in range(blocks):
            final_cw.append(e_blocks[b][i])

    # Build matrix & function mask
    mat = [[0] * size for _ in range(size)]
    func = [[False] * size for _ in range(size)]

    def set_func(r, c, val):
        if 0 <= r < size and 0 <= c < size:
            mat[r][c] = 1 if val else 0
            func[r][c] = True

    def draw_finder(r0, c0):
        for dr in range(-1, 8):
            for dc in range(-1, 8):
                r, c = r0 + dr, c0 + dc
                if not (0 <= r < size and 0 <= c < size):
                    continue
                if 0 <= dr <= 6 and 0 <= dc <= 6:
                    dark = (dr in (0, 6) or dc in (0, 6) or (2 <= dr <= 4 and 2 <= dc <= 4))
                else:
                    dark = False
                set_func(r, c, dark)

    draw_finder(0, 0)
    draw_finder(0, size - 7)
    draw_finder(size - 7, 0)

    # Timing patterns
    for i in range(8, size - 8):
        set_func(6, i, (i % 2) == 0)
        set_func(i, 6, (i % 2) == 0)

    # Alignment patterns
    for ar in align:
        for ac in align:
            if func[ar][ac]:
                continue
            for dr in range(-2, 3):
                for dc in range(-2, 3):
                    dark = (max(abs(dr), abs(dc)) != 1)
                    set_func(ar + dr, ac + dc, dark)

    # Reserve format info areas + dark module
    for i in range(9):
        if i != 6:
            set_func(8, i, False)
            set_func(i, 8, False)
    for i in range(8):
        set_func(8, size - 1 - i, False)
        set_func(size - 1 - i, 8, False)
    set_func(size - 8, 8, True)

    # Version information blocks for QR Versions >= 7
    if ver >= 7:
        vbits = version_info_bits(ver)
        for i in range(18):
            bit = (vbits >> i) & 1
            r = i // 3
            c_off = size - 11 + (i % 3)
            set_func(r, c_off, bool(bit))
            set_func(c_off, r, bool(bit))

    # Place data bits in zigzag
    data_bits = []
    for cw in final_cw:
        for sh in range(7, -1, -1):
            data_bits.append((cw >> sh) & 1)
    bi = 0
    up = True
    c = size - 1
    while c > 0:
        if c == 6:
            c -= 1
        rows = range(size - 1, -1, -1) if up else range(size)
        for r in rows:
            for dc in (0, -1):
                cc = c + dc
                if not func[r][cc]:
                    bit = data_bits[bi] if bi < len(data_bits) else 0
                    bi += 1
                    # Mask 0: (r + c) % 2 == 0
                    if ((r + cc) & 1) == 0:
                        bit ^= 1
                    mat[r][cc] = bit
        up = not up
        c -= 2

    # Format bits for ECC Level L (01) + Mask 0 (000) -> 5-bit data 0b01000
    # Precomputed BCH(15,5) + XOR 0x5412 = 0b111011111000100 (0x77C4)
    fmt = 0x77C4
    for i in range(6):
        b = (fmt >> (14 - i)) & 1
        mat[8][i] = b
        mat[size - 1 - i][8] = b
    mat[8][7] = (fmt >> 8) & 1
    mat[size - 7][8] = (fmt >> 8) & 1
    mat[8][8] = (fmt >> 7) & 1
    mat[8][size - 8] = (fmt >> 7) & 1
    mat[7][8] = (fmt >> 6) & 1
    mat[8][size - 7] = (fmt >> 6) & 1
    for i in range(6):
        b = (fmt >> (5 - i)) & 1
        mat[5 - i][8] = b
        mat[8][size - 6 + i] = b

    return mat


def matrix_to_svg_uri(mat) -> str:
    n = len(mat)
    q = 4  # ISO/IEC 18004 compliant 4-module quiet zone
    dim = n + 2 * q
    rects = []
    for r, row in enumerate(mat):
        c = 0
        while c < n:
            if row[c]:
                start = c
                while c < n and row[c]:
                    c += 1
                rects.append(f"M{start + q} {r + q}h{c - start}v1h-{c - start}z")
            else:
                c += 1
    svg = (
        f"<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 {dim} {dim}' shape-rendering='crispEdges'>"
        f"<rect width='{dim}' height='{dim}' fill='#ffffff'/>"
        f"<path fill='#111111' d='{''.join(rects)}'/></svg>"
    )
    return "data:image/svg+xml;utf8," + urllib.parse.quote(svg)


def escape_wifi(s: str) -> str:
    return re.sub(r'([\\;,:"])', r'\\\1', s)


def split_nmcli_terse(line: str) -> list[str]:
    """Split an `nmcli -t` line on unescaped colons and unescape `\\:` / `\\\\`."""
    parts: list[str] = []
    buf: list[str] = []
    i = 0
    n = len(line)
    while i < n:
        ch = line[i]
        if ch == "\\" and i + 1 < n:
            buf.append(line[i + 1])
            i += 2
        elif ch == ":":
            parts.append("".join(buf))
            buf = []
            i += 1
        else:
            buf.append(ch)
            i += 1
    parts.append("".join(buf))
    return parts


def query_nmcli(conn_name: str):
    target = conn_name.strip()
    if not target:
        try:
            raw = subprocess.check_output(
                ["nmcli", "-t", "-f", "NAME,TYPE,ACTIVE", "connection", "show", "--active"],
                stderr=subprocess.DEVNULL, text=True,
            )
            for line in raw.splitlines():
                parts = split_nmcli_terse(line)
                if len(parts) >= 3 and parts[1] == "802-11-wireless" and parts[2] == "yes":
                    target = parts[0]
                    break
        except Exception:
            pass

    ssid, key_mgmt, psk = "", "", ""
    if target:
        try:
            raw = subprocess.check_output(
                ["nmcli", "-s", "-g", "802-11-wireless.ssid,802-11-wireless-security.key-mgmt,802-11-wireless-security.psk",
                 "connection", "show", "--", target],
                stderr=subprocess.DEVNULL, text=True,
            )
            lines = raw.splitlines()
            ssid = lines[0].strip() if len(lines) > 0 else target
            key_mgmt = lines[1].strip().lower() if len(lines) > 1 else ""
            psk = lines[2].strip() if len(lines) > 2 else ""
        except Exception:
            pass

    if not ssid:
        try:
            raw = subprocess.check_output(["nmcli", "device", "wifi", "show-password"], stderr=subprocess.DEVNULL, text=True)
            for line in raw.splitlines():
                if line.startswith("SSID:"):
                    ssid = line.split(":", 1)[1].strip()
                elif line.startswith("Security:"):
                    key_mgmt = line.split(":", 1)[1].strip().lower()
                elif line.startswith("Password:"):
                    psk = line.split(":", 1)[1].strip()
        except Exception:
            pass

    if not ssid:
        return None
    if not psk or "none" in key_mgmt:
        sec = "nopass"
    elif "wep" in key_mgmt:
        sec = "WEP"
    else:
        sec = "WPA"
    return ssid, sec, psk


def main():
    conn = sys.argv[1] if len(sys.argv) > 1 else ""
    creds = query_nmcli(conn)
    if not creds:
        print(json.dumps({"ok": False, "error": "No active Wi-Fi credentials found"}))
        return
    ssid, sec, psk = creds
    payload = f"WIFI:T:{sec};S:{escape_wifi(ssid)};P:{escape_wifi(psk)};;"
    try:
        mat = encode_qr_matrix(payload)
    except ValueError as exc:
        print(json.dumps({"ok": False, "error": str(exc)}))
        return
    print(json.dumps({
        "ok": True,
        "ssid": ssid,
        "security": sec,
        "password": psk,
        "svgUri": matrix_to_svg_uri(mat),
    }))


if __name__ == "__main__":
    main()
