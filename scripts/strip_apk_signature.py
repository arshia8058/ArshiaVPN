#!/usr/bin/env python3
"""Copy an APK without its signature.

Drops the v1 (JAR) signature files from META-INF and, by rewriting the zip,
the APK Signing Block (v2/v3) that sits before the central directory. Every
entry keeps its compression (resources.arsc and anything stored stays
stored), so `zipalign` and `apksigner sign` can follow.

usage: strip_apk_signature.py IN.apk OUT.apk
"""
import re
import sys
import zipfile

SIG = re.compile(r"^META-INF/([^/]+\.(SF|RSA|DSA|EC)|MANIFEST\.MF)$", re.I)


def main(src: str, dst: str) -> None:
    with zipfile.ZipFile(src) as zin, zipfile.ZipFile(dst, "w") as zout:
        for info in zin.infolist():
            if SIG.match(info.filename):
                continue
            out = zipfile.ZipInfo(info.filename, info.date_time)
            out.compress_type = info.compress_type
            out.external_attr = info.external_attr
            out.create_system = info.create_system
            zout.writestr(out, zin.read(info.filename))


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2])
