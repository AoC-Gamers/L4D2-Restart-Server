"""Build and verify the single SourceMod installer."""
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
from zipfile import ZipFile, ZIP_DEFLATED

MAP = Path("scripts/package/package-map.json")
PRODUCT = json.loads(MAP.read_text())
SOURCE = Path(PRODUCT["source"])
SMX = Path(PRODUCT["plugin"])
BUILD = Path(".build/smx")
BINARY = BUILD / SMX
RECEIPT = BUILD / "build.json"
STAGE = Path(".build/package-smx")
SDK = Path("deps/sourcemod-linux/addons/sourcemod/scripting")


def identity():
    inputs = [MAP, Path("scripts/deps/dependencies.lock.json"), SOURCE, BINARY,
              *sorted(SOURCE.parent.glob("include/*.inc"))]
    return {str(path): hashlib.sha256(path.read_bytes()).hexdigest() for path in inputs}


def build():
    BINARY.parent.mkdir(parents=True, exist_ok=True)
    RECEIPT.unlink(missing_ok=True)
    BINARY.unlink(missing_ok=True)
    subprocess.run([SDK / "spcomp64", SOURCE, "-E", f"-i{SOURCE.parent}/include",
                    "-ideps/include", f"-i{SDK}/include", f"-o{BINARY}"], check=True)
    RECEIPT.write_text(json.dumps(identity(), indent=2))


def inventory():
    if json.loads(RECEIPT.read_text()) != identity():
        sys.exit("Build inputs or binary changed. Run make build-smx.")
    if BINARY.read_bytes()[:4] != b"FFPS":
        sys.exit("Invalid SMX signature")
    files = {name: Path(name).read_bytes() for name in
             [PRODUCT["source"], PRODUCT["api"], *PRODUCT["documents"]]}
    if not all(data.strip() for data in files.values()):
        sys.exit("Empty source or document")
    return {**files, str(SMX): BINARY.read_bytes()}


def validate(files):
    actual = {str(p.relative_to(STAGE)): p.read_bytes() for p in STAGE.rglob("*") if p.is_file()}
    if actual != files:
        sys.exit("Unexpected staging contents")


def release(files):
    channel = os.environ["CHANNEL"]
    if not re.fullmatch(r"[a-zA-Z0-9][a-zA-Z0-9.+-]{0,79}", channel) or ".." in channel:
        sys.exit("Invalid release channel")
    output = Path("dist/release") / f"{PRODUCT['slug']}-{channel}.zip"
    output.parent.mkdir(parents=True, exist_ok=True)
    with ZipFile(output, "w", ZIP_DEFLATED) as archive:
        for name in files:
            archive.write(STAGE / name, name)
    with ZipFile(output) as archive:
        if sorted(archive.namelist()) != sorted(files) or any(
                archive.read(name) != data for name, data in files.items()):
            sys.exit("ZIP differs from the validated build")
    print(output)


if __name__ == "__main__":
    command = sys.argv[1]
    if command == "build":
        build()
    else:
        files = inventory()
        if command == "stage":
            if STAGE.exists():
                shutil.rmtree(STAGE)
            for name, data in files.items():
                target = STAGE / name
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_bytes(data)
        validate(files)
        if command == "release":
            release(files)
