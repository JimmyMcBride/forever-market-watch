"""Create the standalone addon ZIP. Never package an installed game folder."""
import argparse
import hashlib
import json
import re
import struct
from pathlib import Path
from zipfile import ZipFile, ZipInfo

ROOT = Path(__file__).resolve().parents[1]
ADDON = "ForeverMarketWatch"
MODULES = """MarketData PriceHistoryData MarketHistoryData Watchlist Pricing Companion LocalHistory Alerts Scan
PriceView LivePrice PriceHistory PricingAPI MarketWatch Advisor Transactions TransactionsView AuctionTab""".split()
PLACEHOLDERS = {
    "MarketHistoryData.lua": "294351fa82057fa178801d05062536ef8a326549f76f028d18c06b8ca1213e36",
    "MarketData.lua": "860fa330c6a0dd6c3ec6d01128193c9a84ffad3c9d0075ac826b1dcc0eb7051e",
    "PriceHistoryData.lua": "f4777170848aaa78be1ad232745b910e3ede9f70f9a5d9bb27b4f8932ae0fd93",
}


def files(root=ROOT, tag=None):
    folder = root / ADDON
    toc = ADDON + ".toc"
    icon = "Media/Icon.tga"
    modules = [name + ".lua" for name in MODULES]
    content = {}
    for name in [toc, *modules, icon, "LICENSE", "CREDITS.md"]:
        path = (root if name in {"LICENSE", "CREDITS.md"} else folder) / name
        if path.resolve() != path or not path.is_file() or path.stat().st_size == 0:
            raise ValueError(f"Missing, empty or linked release input: {name}")
        data = path.read_bytes()
        if name in PLACEHOLDERS and hashlib.sha256(data).hexdigest() != PLACEHOLDERS[name]:
            raise ValueError(f"Refusing changed placeholder {name}. Restore the clean source stub.")
        content[f"{ADDON}/{name}"] = data

    manifest = content[f"{ADDON}/{toc}"].decode("utf-8")
    lines = [line.strip() for line in manifest.splitlines() if line.strip()]
    if [line for line in lines if not line.startswith("#")] != modules:
        raise ValueError("Review module order and update the package allowlist.")
    if {path.name for path in folder.glob("*.lua")} != set(modules):
        raise ValueError("Unexpected Lua file or missing module in the addon folder.")
    fields = {
        "Interface": "16001", "Title": "Forever Market Watch",
        "IconTexture": r"Interface\AddOns\ForeverMarketWatch\Media\Icon",
        "SavedVariables": "FMWSettings, FMWWatchlist, FMWTransactions, FMWPrices, FMWLocalHistory",
    }
    for field, expected in fields.items():
        if re.findall(rf"^## {field}: (.*)$", manifest, re.M) != [expected]:
            raise ValueError(f"Unexpected manifest field {field}")
    versions = re.findall(r"^## Version: (.*)$", manifest, re.M)
    if len(versions) != 1 or not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", versions[0]):
        raise ValueError("Expected one numeric major.minor.patch version.")
    if tag is not None and tag != "v" + versions[0]:
        raise ValueError("Release tag does not match the manifest version.")
    image = content[f"{ADDON}/{icon}"]
    width, height, bits = struct.unpack_from("<HHB", image, 12)
    if width != height or width not in (32, 64, 128, 256, 512) or bits not in (24, 32) or image[2] not in (2, 10):
        raise ValueError("Invalid addon icon")
    return versions[0], content


def wowup_manifest(path, version):
    """Describe the installable ZIP for WowUp's GitHub provider."""
    with ZipFile(path) as archive:
        toc = archive.read(f"{ADDON}/{ADDON}.toc").decode("utf-8").splitlines()
    if path.name != f"{ADDON}-{version}.zip":
        raise ValueError("Unexpected ZIP filename")
    expected = {"Title": "Forever Market Watch", "Version": version, "Interface": "16001"}
    fields = {}
    for key, value in expected.items():
        prefix = f"## {key}:"
        values = [line[len(prefix):].strip() for line in toc if line.startswith(prefix)]
        if values != [value]:
            raise ValueError(f"Invalid packaged {key}")
        fields[key] = values[0]
    release = {
        "name": fields["Title"], "version": fields["Version"], "filename": path.name,
        "nolib": False, "metadata": [{"flavor": "forever", "interface": int(fields["Interface"])}],
    }
    return (json.dumps({"releases": [release]}, indent=2) + "\n").encode("utf-8")


def build(out, root=ROOT, tag=None):
    version, content = files(root, tag)
    out.mkdir(exist_ok=True, parents=True)
    path = out / f"{ADDON}-{version}.zip"
    # Stored entries avoid differences between zlib versions and build hosts.
    with ZipFile(path, "w") as archive:
        for name, data in sorted(content.items()):
            info = ZipInfo(name, (1980, 1, 1, 0, 0, 0))
            info.create_system = 3
            info.external_attr = 0o100644 << 16
            archive.writestr(info, data)
    with ZipFile(path) as archive:
        if archive.testzip() or archive.namelist() != sorted(content):
            raise ValueError("ZIP integrity or layout failure")
        if any(archive.read(name) != data for name, data in content.items()):
            raise ValueError("ZIP differs from source")
    digest = hashlib.sha256(path.read_bytes()).hexdigest()
    path.with_suffix(".zip.sha256").write_bytes(f"{digest}  {path.name}\n".encode())
    (out / "release.json").write_bytes(wowup_manifest(path, version))
    return path


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", type=Path, default=ROOT / "dist")
    parser.add_argument("--tag")
    args = parser.parse_args()
    print(build(args.out, tag=args.tag))
