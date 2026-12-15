#!/usr/bin/env python3
"""Bump AvianLens Major.Minor.Patch version + alphanumeric release tag across iOS, Watch & Extensions.

Usage:
  python3 scripts/bump_version.py 1.5.1 --tag 1.5.1-b1 --build 1
  python3 scripts/bump_version.py --patch
  python3 scripts/bump_version.py --minor
"""
from __future__ import annotations

import argparse
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PROJECT_YML = ROOT / "ios" / "project.yml"


def main() -> None:
    parser = argparse.ArgumentParser(description="Bump AvianLens semantic version & alphanumeric release tag.")
    parser.add_argument("version", nargs="?", help="Explicit Major.Minor.Patch version (e.g. 1.5.0)")
    parser.add_argument("--major", action="store_true", help="Increment Major version (X.0.0)")
    parser.add_argument("--minor", action="store_true", help="Increment Minor version (x.Y.0)")
    parser.add_argument("--patch", action="store_true", help="Increment Patch version (x.y.Z)")
    parser.add_argument("--build", type=int, default=1, help="Numeric CFBundleVersion for TestFlight (default: 1)")
    parser.add_argument("--tag", type=str, default="", help="Alphanumeric display tag (e.g. 1.5.0-b1)")
    args = parser.parse_args()

    text = PROJECT_YML.read_text(encoding="utf-8")
    m = re.search(r'MARKETING_VERSION:\s*"(\d+)\.(\d+)\.(\d+)"', text)
    if not m:
        raise SystemExit("Could not find MARKETING_VERSION in ios/project.yml")
    maj, mn, pat = int(m.group(1)), int(m.group(2)), int(m.group(3))

    if args.version:
        if not re.fullmatch(r"\d+\.\d+\.\d+", args.version):
            raise SystemExit("Version must be numeric Major.Minor.Patch (e.g. 1.5.0) for App Store Connect.")
        new_ver = args.version
    elif args.major:
        new_ver = f"{maj + 1}.0.0"
    elif args.minor:
        new_ver = f"{maj}.{mn + 1}.0"
    elif args.patch:
        new_ver = f"{maj}.{mn}.{pat + 1}"
    else:
        raise SystemExit("Provide an explicit version (e.g. 1.5.0) or --major / --minor / --patch.")

    new_build = str(max(1, args.build))
    new_tag = args.tag.strip() or f"{new_ver}-b{new_build}"

    text = re.sub(r'MARKETING_VERSION:\s*"[^"]+"', f'MARKETING_VERSION: "{new_ver}"', text)
    text = re.sub(r'CURRENT_PROJECT_VERSION:\s*"[^"]+"', f'CURRENT_PROJECT_VERSION: "{new_build}"', text)
    text = re.sub(r'CFBundleShortVersionString:\s*"[^"]+"', f'CFBundleShortVersionString: "{new_ver}"', text)
    text = re.sub(r'CFBundleVersion:\s*"[^"]+"', f'CFBundleVersion: "{new_build}"', text)
    text = re.sub(r'AvianLensReleaseTag:\s*"[^"]+"', f'AvianLensReleaseTag: "{new_tag}"', text)

    PROJECT_YML.write_text(text, encoding="utf-8")
    print(f"Updated ios/project.yml -> Version {new_ver} (Build {new_build}) | Tag: {new_tag}")


if __name__ == "__main__":
    main()
