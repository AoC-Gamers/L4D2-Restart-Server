"""Fetch pinned build inputs, validating cached downloads on every use."""
import hashlib
import json
import os
from pathlib import Path
import re
import sys
import tarfile
import urllib.request


def obtain(entry, path):
    path.parent.mkdir(parents=True, exist_ok=True)
    if not path.exists():
        with urllib.request.urlopen(entry["url"], timeout=90) as response:
            data = response.read()
        if hashlib.sha256(data).hexdigest() != entry["sha256"]:
            sys.exit(f"Checksum mismatch for {path}")
        path.write_bytes(data)
    elif hashlib.sha256(path.read_bytes()).hexdigest() != entry["sha256"]:
        sys.exit(f"Invalid cache, remove {path} and retry")


lock = json.loads(Path("scripts/deps/dependencies.lock.json").read_text())
sdk = lock["sourcemod"]
series = os.environ["SOURCEMOD_VERSION"]
if not re.fullmatch(r"[0-9]+\.[0-9]+", series) or not sdk["version"].startswith(series + "."):
    sys.exit(f"SOURCEMOD_VERSION must match the locked series for {sdk['version']}")
if sys.argv[1:] == ["--check-version"]:
    sys.exit(0)

archive = Path("deps/sourcemod-linux.tar.gz")
obtain(sdk["linux"], archive)
with tarfile.open(archive) as bundle:
    for member in bundle:
        name = member.name.removeprefix("./")
        prefix = "addons/sourcemod/scripting/"
        if name == prefix + "spcomp64" or name.startswith(prefix + "include/"):
            bundle.extract(member, "deps/sourcemod-linux", filter="data")
for name, entry in lock["includes"].items():
    obtain(entry, Path("deps/include") / name)
print("Verified SourceMod", sdk["version"], "and", len(lock["includes"]), "external includes")
