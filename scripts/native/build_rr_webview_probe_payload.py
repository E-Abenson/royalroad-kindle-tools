#!/usr/bin/env python3
"""Build a deterministic KPP Mods extension payload for direct SDK-store install.

KPP Mods discovers extensions by scanning its SDK source-store directory. Do
not wrap this payload in an IPK: the eInk SDK's opkg overlay_root option is
used for free-space checks, not as a redirect for package-file extraction.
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
EXPECTED_VERSION = "1.0.8-r4"
EXPECTED_MODULE = "lib/libkppmods-rr-webview-probe.so"


def deterministic_tar_gz(entries: list[tuple[str, bytes, int]]) -> bytes:
    output = io.BytesIO()
    with gzip.GzipFile(
        fileobj=output, mode="wb", filename="", mtime=0, compresslevel=9
    ) as zipped:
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


def build(module: Path, output_dir: Path) -> Path:
    manifest_path = EXTENSION_SOURCE / "manifest.json"
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    if manifest.get("schema_version") != 2:
        raise ValueError("KPP Mods extension manifest schema must be version 2")
    if manifest.get("id") != EXPECTED_ID or manifest.get("version") != EXPECTED_VERSION:
        raise ValueError("Extension manifest ID/version does not match the reviewed payload")
    modules = manifest.get("modules", [])
    declared_processes = {
        item.get("process") for item in modules
        if item.get("path") == EXPECTED_MODULE
    }
    if declared_processes != {"kppmainapp", "webreader"}:
        raise ValueError("Manifest must target the KPPMainApp job ID (kppmainapp) and WebReader for the Royal Road page-text sample")
    if manifest.get("needs") != []:
        raise ValueError("This standalone probe payload must not introduce dependencies")
    if not module.is_file() or module.stat().st_size == 0:
        raise ValueError(f"Missing native module: {module}")

    manifest_bytes = (
        json.dumps(manifest, indent=2, ensure_ascii=False) + "\n"
    ).encode("utf-8")
    module_bytes = module.read_bytes()
    extension_root = f"usr/lib/kppmods/extensions/{EXPECTED_ID}"
    payload = deterministic_tar_gz([
        (f"{extension_root}/manifest.json", manifest_bytes, 0o644),
        (f"{extension_root}/{EXPECTED_MODULE}", module_bytes, 0o755),
    ])

    output_dir.mkdir(parents=True, exist_ok=True)
    destination = output_dir / "rr-webview-probe-payload.tar.gz"
    destination.write_bytes(payload)
    digest = hashlib.sha256(payload).hexdigest()
    (output_dir / (destination.name + ".sha256")).write_text(
        f"{digest}  {destination.name}\n", encoding="ascii"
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
