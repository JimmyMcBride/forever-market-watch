"""Exercise clean install, upgrade and packaging using isolated test data."""
import argparse
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
from zipfile import ZipFile

from package import ROOT, ADDON, PLACEHOLDERS, build, files


def run(*cmd, cwd=ROOT, **env):
    subprocess.run(cmd, cwd=cwd, env={**os.environ, **env}, check=True)


def check(temp, tag):
    version, _ = files(tag=tag)
    for path in [ROOT / "README.md", *ROOT.glob("docs/*.md")]:
        for link in re.findall(r"\]\(([^)]+)\)", path.read_text(encoding="utf-8")):
            if "://" not in link and not link.startswith("#") and not (path.parent / link.split("#")[0]).exists():
                raise ValueError(f"Broken link in {path.name}: {link}")
    if f"v{version}" not in (ROOT / "README.md").read_text(encoding="utf-8").splitlines()[0]:
        raise ValueError("Update README version")
    suites = sorted(ROOT.glob("test_*.lua"))
    run("luac5.1", "-p", *(ROOT / ADDON).glob("*.lua"), *suites)
    for suite in suites:
        run("lua5.1", suite)
    run("lua5.1", ROOT / "test_watchlist.lua", FMW_TEST_EUI="1")
    run(sys.executable, "-m", "unittest", "-q", "test_fmw")

    first = build(temp / "first", tag=tag)
    with ZipFile(first) as archive:
        archive.extractall(temp / "install")
    run("lua5.1", ROOT / "test_watchlist.lua", cwd=temp / "install", FMW_TEST_STANDALONE="1")

    # The legacy Linux installer must also copy Media and preserve both generated exports.
    target = temp / "game/_forever_/Interface/AddOns"
    addon = target / ADDON
    addon.mkdir(parents=True)
    for name in PLACEHOLDERS:
        (addon / name).write_bytes(b"-- sentinel")
    run(sys.executable, ROOT / "fmw.py", "install", "--addons", target, XDG_STATE_HOME=str(temp / "state"))
    if any((addon / name).read_bytes() != b"-- sentinel" for name in PLACEHOLDERS):
        raise ValueError("Upgrade lost generated data")
    if (addon / "Media/Icon.tga").read_bytes() != (ROOT / ADDON / "Media/Icon.tga").read_bytes():
        raise ValueError("Upgrade missing the icon")

    # The package remains identical with private or unrelated files nearby.
    staging = temp / "staging"
    shutil.copytree(temp / "install", staging)
    for name in ("LICENSE", "CREDITS.md"):
        (staging / ADDON / name).rename(staging / name)
    (staging / ADDON / "private.sqlite3").write_bytes(b"private")
    (staging / "config.json").write_bytes(b"private")
    if build(temp / "second", staging).read_bytes() != first.read_bytes():
        raise ValueError("Release is not reproducible")
    for name in [*PLACEHOLDERS, ADDON + ".toc"]:
        path = staging / ADDON / name
        clean = path.read_bytes()
        path.write_bytes(clean + b"\nPrivate.lua\n")
        try:
            files(staging)
        except ValueError:
            pass
        else:
            raise ValueError(f"Accepted changed input {name}")
        path.write_bytes(clean)
    final = build(ROOT / "dist", tag=tag)
    if final.read_bytes() != first.read_bytes():
        raise ValueError("Final ZIP differs from the verified install")
    print(f"Verified {final.name} and SHA-256 sidecar")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--tag")
    with tempfile.TemporaryDirectory() as directory:
        check(Path(directory), parser.parse_args().tag)
