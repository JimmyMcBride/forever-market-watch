"""Choose a numeric release version and stamp only a disposable git archive."""
import re
import subprocess
import sys
from pathlib import Path

FILES = ['ForeverMarketWatch/ForeverMarketWatch.toc', 'README.md', 'docs/BETA.md']


def numeric_tags(*args):
    tags = subprocess.check_output(["git", "tag", *args], text=True).splitlines()
    return [tuple(map(int, tag[1:].split("."))) for tag in tags
            if re.fullmatch(r"v[0-9]+[.][0-9]+[.][0-9]+", tag)]


def next_version(base, tags):
    if not tags or base > max(tags):
        return base
    major, minor, patch = max(tags)
    if base[:2] != (major, minor):
        raise ValueError("Do not stamp an older release line as a newer one")
    return major, minor, patch + 1


def stamp(folder):
    if folder.resolve() == Path.cwd().resolve() or (folder / ".git").exists():
        raise ValueError("Use a disposable git archive")
    toc = (folder / FILES[0]).read_text()
    old, = re.findall(r"^## Version: ([0-9]+[.][0-9]+[.][0-9]+)$", toc, re.M)
    if numeric_tags("--points-at", "HEAD"):
        return  # Re-running an already tagged push must not create another update.
    version = next_version(tuple(map(int, old.split("."))), numeric_tags())
    new = ".".join(map(str, version))
    if old != new:
        for file in FILES:
            path = folder / file
            path.write_text(path.read_text().replace(old, new))

    print("v" + new)


if __name__ == "__main__":
    stamp(Path(sys.argv[1]))
