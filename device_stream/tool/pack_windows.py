"""Publish a complete ZIP and, when possible, a changed-files ZIP."""
import argparse
import hashlib
import json
from pathlib import Path, PurePosixPath
import zipfile

MANIFEST = "device_stream_manifest.json"


def digest(data):
    return hashlib.sha256(data).hexdigest()


def safe_name(name):
    path = PurePosixPath(name)
    if path.is_absolute() or ".." in path.parts or "\\" in name or ":" in name:
        raise ValueError(f"Invalid archive path: {name}")
    return name


def package(source, output, build, previous=None, previous_build=None):
    output.mkdir(parents=True, exist_ok=True)
    files = {
        safe_name(path.relative_to(source).as_posix()): path
        for path in sorted(source.rglob("*"))
        if path.is_file() and path.name != MANIFEST
    }
    if "device_stream.exe" not in files or not (
        "data/app.so" in files or "data/app.dll" in files
    ):
        raise ValueError("Incomplete Windows bundle")
    hashes = {name: digest(path.read_bytes()) for name, path in files.items()}
    manifest = {"build": build, "files": hashes}
    changed = list(files)
    removed = []
    old_hashes = None
    if previous and previous_build is not None and previous_build < build:
        try:
            with zipfile.ZipFile(previous) as old:
                old_hashes = {
                    safe_name(info.filename): digest(old.read(info))
                    for info in old.infolist()
                    if not info.is_dir() and info.filename != MANIFEST
                }
        except (OSError, ValueError, zipfile.BadZipFile):
            print("Previous bundle unavailable; publishing full update.")
    if old_hashes is not None:
        changed = [name for name in files if hashes[name] != old_hashes.get(name)]
        removed = sorted(set(old_hashes) - set(files))
        patch_name = f"DeviceStream-Windows-from-{previous_build}.zip"
        manifest["patch"] = {
            "base": previous_build,
            "asset": patch_name,
            "unchanged": [name for name in files if name not in changed],
            "removed": removed,
        }
    def write_zip(path, names):
        with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as archive:
            for name in names:
                archive.write(files[name], name)
            archive.writestr(MANIFEST, json.dumps(manifest, separators=(",", ":")))

    full = output / "DeviceStream-Windows.zip"
    write_zip(full, list(files))
    if "patch" in manifest:
        patch = output / manifest["patch"]["asset"]
        write_zip(patch, changed)
        if patch.stat().st_size >= full.stat().st_size:
            patch.unlink()
            del manifest["patch"]
            write_zip(full, list(files))
    (output / "DeviceStream-Windows-manifest.json").write_text(
        json.dumps(manifest, separators=(",", ":")), encoding="utf-8"
    )


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--source", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--build", type=int, required=True)
    parser.add_argument("--previous", type=Path)
    parser.add_argument("--previous-build", type=int)
    args = parser.parse_args()
    package(args.source, args.output, args.build, args.previous, args.previous_build)
