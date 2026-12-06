"""Record byte comparisons against the published elkjs tarball and its gitHead."""
import base64
import hashlib
import io
import json
import tarfile
import urllib.request
import zipfile
from pathlib import Path

root = Path(__file__).resolve().parent
lock = json.loads((root / "package-lock.json").read_text(encoding="utf-8"))
entry = lock["packages"]["node_modules/elkjs"]
def download(url):
    with urllib.request.urlopen(url, timeout=60) as response:
        return response.read()
metadata_url = "https://registry.npmjs.org/elkjs/" + entry["version"]
metadata = json.loads(download(metadata_url))
if metadata["dist"]["integrity"] != entry["integrity"] or metadata["dist"]["tarball"] != entry["resolved"]:
    raise RuntimeError("Published elkjs metadata differs from lockfile")
commit = metadata["gitHead"]
if len(commit) != 40 or any(c not in "0123456789abcdef" for c in commit):
    raise RuntimeError("Invalid upstream gitHead")
tarball = download(entry["resolved"])
actual_integrity = "sha512-" + base64.b64encode(hashlib.sha512(tarball).digest()).decode()
if actual_integrity != entry["integrity"]:
    raise RuntimeError("elkjs tarball integrity mismatch")
source_url = "https://codeload.github.com/kieler/elkjs/zip/" + commit
source_bytes = download(source_url)
checks = {}
with tarfile.open(fileobj=io.BytesIO(tarball), mode="r:gz") as published, zipfile.ZipFile(io.BytesIO(source_bytes)) as source:
    prefix = "elkjs-" + commit + "/"
    for member in published.getmembers():
        if not member.isfile() or not member.name.startswith("package/lib/"):
            continue
        relative = member.name.removeprefix("package/")
        data = published.extractfile(member).read()
        installed = (root / "node_modules/elkjs" / relative).read_bytes()
        upstream = source.read(prefix + relative)
        if installed != data or upstream != data:
            raise RuntimeError("elkjs differs from tarball or gitHead: " + relative)
        checks["node_modules/elkjs/" + relative] = hashlib.sha256(data).hexdigest()
if not checks:
    raise RuntimeError("No elkjs runtime files verified")
record = {
    "package": "elkjs", "version": entry["version"], "selectedLicense": "EPL-2.0",
    "registryMetadataUrl": metadata_url, "tarballUrl": entry["resolved"],
    "tarballIntegrity": actual_integrity, "upstreamCommit": commit,
    "sourceUrl": "https://github.com/kieler/elkjs/tree/" + commit,
    "sourceArchiveUrl": source_url,
    "sourceArchiveSha256": hashlib.sha256(source_bytes).hexdigest(),
    "verifiedRuntimeFiles": checks,
    "scope": "All published lib files match installed npm files and upstream gitHead byte-for-byte. This is not an independent rebuild of ELK/GWT or a legal certification."
}
(root / "elkjs-source.json").write_text(json.dumps(record, indent=2) + "\n", encoding="utf-8")
print("Verified elkjs runtime files:", len(checks))
