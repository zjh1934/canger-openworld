#!/usr/bin/env python3
"""Keep export_presets.cfg in sync with release-please version and git history.

Usage:
  sync_version.py --check-format  # PR gate: both version strings are valid semver
  sync_version.py --check         # post-stamp gate: version.txt == export_presets.cfg
  sync_version.py                 # build step: stamp name/code
"""
import argparse
import pathlib
import re
import subprocess

ROOT = pathlib.Path(__file__).resolve().parents[2]
VERSION_TXT = ROOT / "version.txt"
PRESETS = ROOT / "export_presets.cfg"


def read_version() -> str:
    return VERSION_TXT.read_text(encoding="utf-8").strip()


def read_preset_version(text: str) -> str:
    m = re.search(r'^version/name="([^"]+)"', text, re.M)
    if not m:
        raise SystemExit("version/name not found in export_presets.cfg")
    return m.group(1)


def commit_count() -> int:
    try:
        out = subprocess.check_output(["git", "rev-list", "--count", "HEAD"], cwd=ROOT)
        return max(1, int(out.decode().strip()))
    except Exception:
        return 1


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", action="store_true")
    ap.add_argument("--check-format", action="store_true")
    args = ap.parse_args()

    version = read_version()
    text = PRESETS.read_text(encoding="utf-8")
    preset_version = read_preset_version(text)
    semver = re.compile(r"^\d+\.\d+\.\d+(?:[-+][0-9A-Za-z.-]+)?$")

    if args.check_format:
        for label, value in (("version.txt", version), ("export_presets.cfg", preset_version)):
            if not semver.match(value):
                raise SystemExit(f"invalid semver in {label}: {value}")
        print(f"semver format ok: version.txt={version}, export_presets.cfg={preset_version}")
        return

    if args.check:
        if preset_version != version:
            raise SystemExit(
                f"version mismatch: version.txt={version} export_presets.cfg={preset_version}"
            )
        print(f"version ok: {version}")
        return

    text = re.sub(r'^version/name="[^"]+"', f'version/name="{version}"', text, flags=re.M)
    code = commit_count()
    text = re.sub(r"^version/code=\d+", f"version/code={code}", text, flags=re.M)
    PRESETS.write_text(text, encoding="utf-8")
    print(f"stamped version/name={version} version/code={code}")


if __name__ == "__main__":
    main()
