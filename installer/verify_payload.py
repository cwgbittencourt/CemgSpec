"""Statically verify the setup ZIP resource against the complete published payload."""
import argparse
import hashlib
import io
import json
from pathlib import Path
import struct
import zipfile

parser = argparse.ArgumentParser()
parser.add_argument("setup", type=Path)
parser.add_argument("published", type=Path)
args = parser.parse_args()
data = args.setup.read_bytes()
start, end = data.find(bytes([80, 75, 3, 4])), data.rfind(bytes([80, 75, 5, 6]))
if start < 0 or end < start:
    raise SystemExit("Embedded ZIP not found")
end += 22 + struct.unpack_from("<H", data, end + 20)[0]
with zipfile.ZipFile(io.BytesIO(data[start:end])) as archive:
    entries = archive.infolist()
    names = [item.filename for item in entries if not item.is_dir()]
    if len(set(names)) != len(names):
        raise SystemExit("Duplicate payload paths")
    expected = {path.relative_to(args.published).as_posix() for path in args.published.rglob("*") if path.is_file()}
    if set(names) != expected:
        raise SystemExit("Payload file list differs from published directory")
    if archive.testzip() is not None:
        raise SystemExit("Payload CRC failed")
    for name in names:
        if archive.read(name) != (args.published / name).read_bytes():
            raise SystemExit("Payload differs from publish: " + name)
    required = ["LICENSE.txt", "wwwroot/licenses/MIT.txt",
                "wwwroot/licenses/THIRD-PARTY-NOTICES-DOTNET.txt",
                "wwwroot/lib/preview/vendor/THIRD-PARTY-NOTICES.txt",
                "runtime-licenses/manifest.json", "BUILD-INFO.json", "elkjs-source.json"]
    for name in required:
        if name not in names or not archive.read(name):
            raise SystemExit("Required notice/provenance missing: " + name)
    runtime = json.loads(archive.read("runtime-licenses/manifest.json").decode("utf-8-sig"))
    if len(runtime) != 4:
        raise SystemExit("Expected four official runtime license/notice files")
    for record in runtime:
        if hashlib.sha256(archive.read(record["path"])).hexdigest() != record["sha256"]:
            raise SystemExit("Runtime notice hash mismatch")
    build = json.loads(archive.read("BUILD-INFO.json").decode("utf-8-sig"))
    if build["localInstallationRequested"]:
        raise SystemExit("Build requested local installation")
    print(json.dumps({"setup": str(args.setup), "bytes": len(data),
        "sha256": hashlib.sha256(data).hexdigest(), "payloadFiles": len(names),
        "crc": "passed", "allFilesMatchPublish": True, "runtimeNotices": len(runtime),
        "sourceCommit": build["sourceCommit"], "localInstallationRequested": False}, indent=2))
