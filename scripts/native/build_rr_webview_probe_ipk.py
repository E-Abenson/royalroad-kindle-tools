#!/usr/bin/env python3
"""Build the small, dependency-pinned KPP Mods WebView probe IPK.

The package contains only its KPP Mods manifest and one ARMHF shared object.
It intentionally has no postinst hook: the Kindle installer first persists the
extension ID in KPP Mods' disabled set, then refreshes the runtime cache.
"""
from __future__ import annotations

import argparse
import gzip
import hashlib
import io
import json
import tarfile
from pathlib import Path


REPO_ROOT = Path(__file__).resolve().parents[2]
EXTENSION_SOURCE = REPO_ROOT / "kppmods" / "royalroad-webview-probe"
EXPECTED_ID = "royalroad-webview-probe"
EXPECTED_VERSION = "1.0.0-r1"
KPPMODS_VERSION = "2.0.0+git.r32.172e9a9-r1"


def tar_gzip(entries: list[tuple[str, bytes, int]]) -> bytes:
    output = io.BytesIO()
    with gzip.GzipFile(fileobj=output, mode="wb", filename="", mtime=0, compresslevel=9) as zipped:
        with tarfile.open(fileobj=zipped, mode="w", format=tarfile.USTAR_FORMAT) as archive:
            for name, contents, mode in entries:
                item = tarfile.TarInfo(name)
                item.size = len(contents)
                item.mode = mode
                item.uid = 0
                item.gid = 0
                item.uname = "root"
                item.gname = "root"
                item.mtime = 0
                archive.addfile(item, io.BytesIO(contents))
    return output.getvalue()


def ar_member(name: str, data: bytes) -> bytes:
    encoded_name = (name + "/").encode("ascii")
    if len(encoded_name) > 16:
        raise ValueError(f"ar member name is too long: {name}")
    header = (
        encoded_name.ljust(16, b" ")
        + b"0".ljust(12, b" ")       # deterministic timestamp
        + b"0".ljust(6, b" ")        # uid
        + b"0".ljust(6, b" ")        # gid
        + b"100644".ljust(8, b" ")   # mode
        + str(len(data)).encode("ascii").ljust(10, b" ")
        + b"\x60\n"
    )
    return header + data + (b"\n" if len(data) & 1 else b"")


def build(module: Path, output_dir: Path) -> Path:
    manifest_path = EXTENSION_SOURCE / "manifest.json"
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    if manifest.get("id") != EXPECTED_ID or manifest.get("version") != EXPECTED_VERSION:
        raise ValueError("Extension manifest ID/version does not match the reviewed package")
    if not module.is_file() or module.stat().st_size == 0:
        raise ValueError(f"Missing native module: {module}")

    package_name = "kppmods-" + EXPECTED_ID
    control = (
        f"Package: {package_name}\n"
        f"Version: {EXPECTED_VERSION}\n"
        "Architecture: kindlehf\n"
        f"Depends: kppmods (= {KPPMODS_VERSION})\n"
        "Description: Passive read-only KPP WebKit widget inventory for Royal Road Kindle Tools\n"
    ).encode("utf-8")

    manifest_bytes = (json.dumps(manifest, indent=2, ensure_ascii=False) + "\n").encode("utf-8")
    extension_root = f"./usr/lib/kppmods/extensions/{EXPECTED_ID}"
    control_tar = tar_gzip([("control", control, 0o644)])
    data_tar = tar_gzip([
        (f"{extension_root}/manifest.json", manifest_bytes, 0o644),
        (f"{extension_root}/lib/libkppmods-rr-webview-probe.so", module.read_bytes(), 0o755),
    ])

    ipk = (
        b"!<arch>\n"
        + ar_member("debian-binary", b"2.0\n")
        + ar_member("control.tar.gz", control_tar)
        + ar_member("data.tar.gz", data_tar)
    )
    output_dir.mkdir(parents=True, exist_ok=True)
    filename = f"{package_name}_{EXPECTED_VERSION}_kindlehf.ipk"
    destination = output_dir / filename
    destination.write_bytes(ipk)
    digest = hashlib.sha256(ipk).hexdigest()
    (output_dir / (filename + ".sha256")).write_text(
        f"{digest}  {filename}\n", encoding="ascii"
    )
    return destination


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--module", required=True, type=Path)
    parser.add_argument("--output-dir", required=True, type=Path)
    args = parser.parse_args()
    destination = build(args.module.resolve(), args.output_dir.resolve())
    print(destination)


if __name__ == "__main__":
    main()
