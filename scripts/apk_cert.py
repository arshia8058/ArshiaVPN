#!/usr/bin/env python3
"""Prints the SHA-256 of the signing certificate(s) in an APK's v2/v3
signature block (APK Signature Scheme v2: the block before the central
directory), one per line. Standard library only."""
import hashlib, struct, sys

V2, V3 = 0x7109871A, 0xF05368C0

def block(data):
    eocd = data.rfind(b"PK\x05\x06")
    if eocd < 0: raise SystemExit("no zip end record")
    cd = struct.unpack_from("<I", data, eocd + 16)[0]
    if data[cd - 16:cd] != b"APK Sig Block 42": raise SystemExit("no APK signing block")
    size = struct.unpack_from("<Q", data, cd - 24)[0]
    start = cd - size - 8
    pairs, pos, end = {}, start + 8, cd - 24
    while pos < end:
        n, = struct.unpack_from("<Q", data, pos); i, = struct.unpack_from("<I", data, pos + 8)
        pairs[i] = data[pos + 12:pos + 8 + n]; pos += 8 + n
    return pairs

def lp(b, o):
    n, = struct.unpack_from("<I", b, o); return b[o + 4:o + 4 + n], o + 4 + n

def certs(scheme):
    out = []
    signers, _ = lp(scheme, 0); o = 0
    while o < len(signers):
        signer, o = lp(signers, o)
        signed, _ = lp(signer, 0)
        _, p = lp(signed, 0)  # digests
        cs, _ = lp(signed, p); q = 0
        while q < len(cs):
            c, q = lp(cs, q); out.append(hashlib.sha256(c).hexdigest())
            break  # the signer's own certificate comes first
    return out

data = open(sys.argv[1], "rb").read()
p = block(data)
scheme = p.get(V3) or p.get(V2)
if scheme is None: raise SystemExit("no v2/v3 signature")
print("\n".join(sorted(set(certs(scheme)))))
