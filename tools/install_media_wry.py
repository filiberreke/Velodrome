#!/usr/bin/env python3
"""Install the pinned Godot WRY addon for the Vélodrome media proof of concept."""

import argparse
import hashlib
from pathlib import Path, PurePosixPath
import shutil
import stat
import tempfile
from urllib.request import urlopen
from zipfile import ZipFile

UPSTREAM = "https://github.com/doceazedo/godot_wry"
WINDOWS_MAC = "v1.0.2"
# v1.0.2 creates a WebContext before initializing GTK on Linux.
LINUX = "v1.0.1"
DIGESTS = {
    WINDOWS_MAC: "706b407aca47df0626df26997a3e825a49c91985a199cead3d0b75d35fca783c",
    LINUX: "0ca9691f4ffab86cea08a321b3b9f504f470d9f392c445098ce7798bc1652423",
}
LINUX_LIBRARY = PurePosixPath("bin/x86_64-unknown-linux-gnu/libgodot_wry.so")
PREFIX = PurePosixPath("godot_wry/addons/godot_wry")
DESTINATION = Path(__file__).resolve().parents[1] / "game/addons/godot_wry"


def install(archive: Path, version: str, destination: Path) -> None:
    if hashlib.sha256(archive.read_bytes()).hexdigest() != DIGESTS[version]:
        raise SystemExit(f"Unexpected SHA-256 for Godot WRY {version}")

    with ZipFile(archive) as release:
        for item in release.infolist():
            path = PurePosixPath(item.filename)
            if not path.is_relative_to(PREFIX):
                continue
            relative = path.relative_to(PREFIX)
            if not relative.parts or relative.parts[0] not in ("WRY.gdextension", "bin", "icons"):
                continue
            if version == LINUX and relative != LINUX_LIBRARY:
                continue
            if version == WINDOWS_MAC and relative == LINUX_LIBRARY:
                continue
            if ".." in relative.parts or stat.S_ISLNK(item.external_attr >> 16):
                raise SystemExit(f"Unexpected archive member: {path}")
            target = destination / relative
            if item.is_dir():
                target.mkdir(parents=True, exist_ok=True)
            else:
                target.parent.mkdir(parents=True, exist_ok=True)
                with release.open(item) as source, target.open("wb") as output:
                    shutil.copyfileobj(source, output)
                if item.external_attr >> 16 & stat.S_IXUSR:
                    target.chmod(0o755)


def download(version: str, archive: Path) -> Path:
    with urlopen(f"{UPSTREAM}/releases/download/{version}/godot_wry.zip", timeout=60) as response:
        archive.write_bytes(response.read())
    return archive


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--archive", type=Path, help=f"Use an existing {WINDOWS_MAC} release ZIP")
    parser.add_argument("--linux-archive", type=Path, help=f"Use an existing {LINUX} release ZIP")
    args = parser.parse_args()
    if DESTINATION.exists():
        raise SystemExit(f"{DESTINATION} already exists")
    DESTINATION.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=DESTINATION.parent) as temporary:
        stage = Path(temporary)
        archive = args.archive or download(WINDOWS_MAC, stage / "godot_wry.zip")
        linux_archive = args.linux_archive or download(LINUX, stage / "godot_wry_linux.zip")
        addon = stage / "godot_wry"
        install(archive, WINDOWS_MAC, addon)
        install(linux_archive, LINUX, addon)
        manifest = addon / "WRY.gdextension"
        # godot-rust's WebView cannot hot-reload in Godot 4.7.
        manifest.write_text(manifest.read_text().replace("reloadable = true", "reloadable = false"))
        addon.rename(DESTINATION)
    print(f"Installed Godot WRY {WINDOWS_MAC} (Windows/macOS) and {LINUX} (Linux) at {DESTINATION}")


if __name__ == "__main__":
    main()
