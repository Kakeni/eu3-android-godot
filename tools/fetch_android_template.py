#!/usr/bin/env python3
"""Descarga solo las plantillas Android de Godot 4.7.2 (android_debug.apk + version.txt) via HTTP Range."""
import io
import os
import struct
import sys
import urllib.request
import zipfile
import zlib
from pathlib import Path

URL = "https://github.com/godotengine/godot-builds/releases/download/4.7.2-stable/Godot_v4.7.2-stable_export_templates.tpz"
OUT_DIR = Path(os.environ["APPDATA"]) / "Godot" / "export_templates" / "4.7.2.stable"
TARGETS = ("templates/version.txt", "templates/android_debug.apk")


class RangeStream(io.RawIOBase):
    def __init__(self, url: str, size: int):
        self.url = url
        self.size = size
        self.pos = 0

    def seekable(self): return True
    def readable(self): return True

    def seek(self, off: int, whence: int = 0) -> int:
        if whence == 0:
            self.pos = off
        elif whence == 1:
            self.pos += off
        else:
            self.pos = self.size + off
        self.pos = max(0, min(self.size, self.pos))
        return self.pos

    def tell(self) -> int:
        return self.pos

    def read(self, n: int = -1) -> bytes:
        if n is None or n < 0:
            n = self.size - self.pos
        if n == 0 or self.pos >= self.size:
            return b""
        end = min(self.size - 1, self.pos + n - 1)
        req = urllib.request.Request(self.url, headers={"Range": f"bytes={self.pos}-{end}"})
        with urllib.request.urlopen(req, timeout=60) as resp:
            data = resp.read()
        self.pos += len(data)
        return data


def stream_member(final_url: str, info: zipfile.ZipInfo, out_path: Path) -> None:
    # Leer cabecera local ZIP (30 bytes) para obtener inicio exacto de los bytes comprimidos
    hdr_req = urllib.request.Request(final_url, headers={"Range": f"bytes={info.header_offset}-{info.header_offset + 29}"})
    with urllib.request.urlopen(hdr_req, timeout=30) as r:
        lhdr = r.read()
    _, _, _, _, _, _, _, _, _, fn_len, ex_len = struct.unpack("<IHHHHHIIIHH", lhdr)
    data_start = info.header_offset + 30 + fn_len + ex_len
    data_end = data_start + info.compress_size - 1

    print(f"Descargando {info.filename} ({info.compress_size / 1048576:.1f} MB, 1 solo stream)...", flush=True)
    req = urllib.request.Request(final_url, headers={"Range": f"bytes={data_start}-{data_end}"})
    decomp = zlib.decompressobj(-zlib.MAX_WBITS) if info.compress_type == zipfile.ZIP_DEFLATED else None
    done = 0
    last_log = 0
    with urllib.request.urlopen(req, timeout=180) as resp, open(out_path, "wb") as dst:
        while True:
            chunk = resp.read(256 * 1024)
            if not chunk:
                break
            done += len(chunk)
            dst.write(decomp.decompress(chunk) if decomp else chunk)
            if done - last_log >= 20 * 1024 * 1024:
                last_log = done
                print(f"  {out_path.name}: {done / 1048576:.1f} / {info.compress_size / 1048576:.1f} MB", flush=True)
        if decomp:
            dst.write(decomp.flush())
    print(f"OK {out_path} ({out_path.stat().st_size / 1048576:.1f} MB)", flush=True)


def main() -> int:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    if (OUT_DIR / "android_debug.apk").exists() and (OUT_DIR / "android_debug.apk").stat().st_size > 50_000_000:
        print("Plantilla android_debug.apk ya existe:", OUT_DIR)
        return 0

    req = urllib.request.Request(URL, method="HEAD")
    with urllib.request.urlopen(req, timeout=20) as r:
        final_url = r.geturl()
        total_size = int(r.headers["Content-Length"])

    with zipfile.ZipFile(RangeStream(final_url, total_size)) as z:
        infos = [z.getinfo(m) for m in TARGETS]

    for info in infos:
        stream_member(final_url, info, OUT_DIR / os.path.basename(info.filename))
    return 0


if __name__ == "__main__":
    sys.exit(main())
