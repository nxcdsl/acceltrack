#!/usr/bin/env python3
"""Generate the 1024x1024 app icon with a pure-stdlib PNG writer.

Optimised: trig only runs for pixels inside the gauge annulus.
"""
import math
import struct
import sys
import zlib

S = 1024
CX = CY = S / 2.0
R_OUT = 336.0
R_IN = 286.0
START = 225.0
SWEEP = 270.0
PROG = 0.62

C_A = (255, 106, 43)
C_B = (255, 168, 84)


def smoothstep(e0, e1, x):
    t = (x - e0) / (e1 - e0)
    if t < 0.0:
        t = 0.0
    elif t > 1.0:
        t = 1.0
    return t * t * (3.0 - 2.0 * t)


def build_rows():
    rows = []
    for y in range(S):
        row = bytearray()
        fy = y + 0.5
        dy = CY - fy
        dy2 = dy * dy
        tt = fy / S
        br = 26.0 + (7.0 - 26.0) * tt
        bg = 26.0 + (7.0 - 26.0) * tt
        bb = 33.0 + (10.0 - 33.0) * tt
        for x in range(S):
            fx = x + 0.5
            dx = fx - CX
            d = math.sqrt(dx * dx + dy2)

            glow = 1.0 - d / (S * 0.62)
            if glow < 0.0:
                glow = 0.0
            glow = glow * glow
            r = br + 46.0 * glow
            g = bg + 20.0 * glow
            b = bb + 6.0 * glow

            disc = 1.0 - smoothstep(S * 0.40, S * 0.415, d)
            if disc < 1.0:
                r *= 0.55 + 0.45 * disc
                g *= 0.55 + 0.45 * disc
                b *= 0.62 + 0.38 * disc

            if d < 34.0:
                hk = 1.0 - smoothstep(30.0, 33.0, d)
                hk2 = 1.0 - smoothstep(13.0, 16.0, d)
                r = r + (18.0 - r) * hk
                g = g + (18.0 - g) * hk
                b = b + (22.0 - b) * hk
                r = r + (255.0 - r) * hk2
                g = g + (122.0 - g) * hk2
                b = b + (52.0 - b) * hk2

            if R_IN - 46.0 < d < R_OUT + 6.0:
                ang = math.degrees(math.atan2(dy, dx))
                a = (START - ang) % 360.0
                half = (R_OUT - R_IN) / 2.0
                mid = (R_OUT + R_IN) / 2.0
                band = 1.0 - smoothstep(0.0, 1.6, abs(d - mid) - half)
                if band > 0.0:
                    if R_IN - 40.0 < d < R_IN + 4.0:
                        for i in range(11):
                            ta = math.radians(START - SWEEP * i / 10.0)
                            rad = R_IN - 34.0 + (10.0 if i <= 6 else 6.0)
                            tx = CX + math.cos(ta) * rad
                            ty = CY - math.sin(ta) * rad
                            dt = (fx - tx) ** 2 + (fy - ty) ** 2
                            if dt < 16.0:
                                tk = (1.0 - smoothstep(2.0, 4.0, math.sqrt(dt))) * 0.8
                                cr, cg, cb = ((250, 250, 252) if i <= 6 else (95, 95, 108))
                                r = r + (cr - r) * tk
                                g = g + (cg - g) * tk
                                b = b + (cb - b) * tk

                    if a <= SWEEP:
                        k = band * 0.92
                        r = r + (42.0 - r) * k
                        g = g + (42.0 - g) * k
                        b = b + (52.0 - b) * k

                        prog = a / (SWEEP * PROG)
                        if prog > 1.0:
                            prog = 1.0
                        ar = C_A[0] + (C_B[0] - C_A[0]) * prog
                        ag = C_A[1] + (C_B[1] - C_A[1]) * prog
                        ab = C_A[2] + (C_B[2] - C_A[2]) * prog
                        r = r + (ar - r) * k
                        g = g + (ag - g) * k
                        b = b + (ab - b) * k

            na = math.radians(START - SWEEP * PROG)
            nx = math.cos(na)
            ny = -math.sin(na)
            along = dx * nx + dy * ny
            if -10.0 < along < R_IN - 40.0:
                perp = abs(dx * (-ny) + dy * nx)
                nk = 1.0 - smoothstep(8.0, 11.0, perp)
                if nk > 0.0:
                    r = r + (246.0 - r) * nk
                    g = g + (246.0 - g) * nk
                    b = b + (250.0 - b) * nk

            if r > 255.0:
                r = 255.0
            if g > 255.0:
                g = 255.0
            if b > 255.0:
                b = 255.0
            row += bytes((int(r), int(g), int(b)))
        rows.append(bytes(row))
    return rows


def main(path):
    rows = build_rows()
    raw = b"".join(b"\x00" + row for row in rows)
    comp = zlib.compress(raw, 6)

    def chunk(tag, data):
        return (struct.pack(">I", len(data)) + tag + data +
                struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF))

    ihdr = struct.pack(">IIBBBBB", S, S, 8, 2, 0, 0, 0)
    png = (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) +
           chunk(b"IDAT", comp) + chunk(b"IEND", b""))
    with open(path, "wb") as f:
        f.write(png)
    print("wrote", path, len(png), "bytes")


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "icon-1024.png")
