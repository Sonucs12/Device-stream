"""Select the official Windows x64 C ABI library from the pinned SDK ZIP."""
import pathlib
import struct
import sys
import zipfile

sdk = pathlib.Path(sys.argv[1])
target = pathlib.Path(sys.argv[2])
matches = []
symbols = (
    b"vpkc_app_run", b"vpkc_new_source_github",
    b"vpkc_new_source_file", b"vpkc_check_for_updates",
    b"vpkc_update_pending_restart", b"vpkc_download_updates",
    b"vpkc_wait_exit_then_apply_updates",
)
for archive in sdk.glob("*.zip"):
    with zipfile.ZipFile(archive) as z:
        for entry in z.infolist():
            if not entry.filename.lower().endswith(".dll"):
                continue
            binary = z.read(entry)
            if binary[:2] != b"MZ" or len(binary) < 64:
                continue
            pe = struct.unpack_from("<I", binary, 0x3C)[0]
            if pe + 6 > len(binary) or binary[pe:pe+4] != b"PE\0\0":
                continue
            if struct.unpack_from("<H", binary, pe + 4)[0] != 0x8664:
                continue
            if all(symbol in binary for symbol in symbols):
                matches.append((entry.filename, binary))
if not matches or any(binary != matches[0][1] for _, binary in matches):
    raise SystemExit("Expected exactly one distinct Windows x64 Velopack C ABI library")
target.mkdir(parents=True, exist_ok=True)
(target / "devicestream_velopack.dll").write_bytes(matches[0][1])
print("Selected official native SDK library:", matches[0][0])
