#!/usr/bin/env python3
"""Generate an SPDX-like SBOM and license inventory for FinnShare.

Usage: python tools/generate-sbom.py [--out-dir sbom]
Writes sbom/finnshare-sbom.json and docs/LICENSE-INVENTORY.md. Uses only the
standard library; run with the project's venv Python to include the actual
installed Python dependency versions. Not legal advice.
"""
from __future__ import annotations

import argparse
import json
import sys
import tomllib
from datetime import datetime, timezone
from importlib import metadata
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def load_engines() -> dict:
    with open(ROOT / "packaging" / "engines.toml", "rb") as f:
        return tomllib.load(f)


def python_components() -> list[dict]:
    out = []
    try:
        dists = metadata.distributions()
    except Exception:
        return out
    seen = set()
    for dist in dists:
        name = dist.metadata.get("Name") or ""
        if not name or name.lower() in seen:
            continue
        if name.lower() in {"finnshare", "pip", "setuptools", "wheel"}:
            continue
        seen.add(name.lower())
        lic = (dist.metadata.get("License-Expression")
               or dist.metadata.get("License") or "").strip()
        if not lic or len(lic) > 120:
            lic = "; ".join(c for c in dist.metadata.get_all("Classifier") or []
                            if c.startswith("License ::"))[:200] or "NOASSERTION"
        out.append({"name": name, "version": dist.version,
                    "license": lic.replace("\n", " "), "type": "python-dependency"})
    return sorted(out, key=lambda c: c["name"].lower())


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--out-dir", default=str(ROOT / "sbom"))
    args = ap.parse_args()
    engines = load_engines()
    fs = engines["finnshare"]
    components = [{
        "name": "FinnShare", "version": fs["version"], "license": fs["license"],
        "type": "application", "upstream": fs["upstream"],
        "upstreamCommit": fs["upstream_commit"],
        "downloadLocation": fs["upstream"],
    }]
    for key, item in engines.items():
        if key == "finnshare":
            continue
        components.append({
            "name": key, "version": item.get("version") or item.get("commit") or "unknown",
            "license": item.get("license", "NOASSERTION"), "type": "external-engine",
            "role": item.get("role", ""), "downloadLocation": item.get("repo", ""),
            "commit": item.get("commit"), "note": item.get("note", ""),
        })
    components += [
        {
            "name": "nostr-tools", "version": "2.25.2",
            "license": "MIT", "type": "bundled-frontend",
            "role": "Local Nostr bundle for wireweave (pages/vendor/nostr-tools.js)",
            "downloadLocation": "https://github.com/nbd-wtf/nostr-tools",
        },
        {
            "name": "xstate", "version": "5.33.3",
            "license": "MIT", "type": "bundled-frontend",
            "role": "Local state-machine bundle for wireweave (pages/vendor/xstate.js)",
            "downloadLocation": "https://github.com/statelyai/xstate",
        },
        {
            "name": "qrcode-generator", "version": "1.4.4",
            "license": "MIT", "type": "bundled-frontend",
            "role": "Local QR bundle for web and native pairing (pages/vendor/qrcode-generator.js)",
            "downloadLocation": "https://github.com/kazuhikoarase/qrcode-generator",
        },
        {
            "name": "FinnUI", "version": "FinnOS SDK (MIT)",
            "license": "MIT", "type": "permissive-library-linked",
            "role": "QML/C++ UI library linked into the GPL finn-share-ui executable",
            "downloadLocation": "https://github.com/Finn-Technologies/FinnOS",
            "note": "FinnUI keeps its MIT license; finn-share-ui as a whole is GPL-3.0-or-later.",
        },
        {
            "name": "Qt 6 / Qt WebEngine", "version": "distribution packages",
            "license": "LGPL-3.0 / GPL-3.0 or commercial",
            "type": "system-library",
            "role": "Qt runtime and hidden WebEngine transport for finn-share-ui",
            "downloadLocation": "https://www.qt.io/",
        },
    ]
    components += python_components()

    sbom = {
        "spdxVersion": "SPDX-2.3",
        "dataLicense": "CC0-1.0",
        "name": "FinnShare",
        "documentNamespace": "https://github.com/Finn-Technologies/Share/sbom/finnshare-" + fs["version"],
        "creationInfo": {"created": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
                         "creators": ["Tool: finnshare tools/generate-sbom.py"]},
        "packages": components,
    }
    out_dir = Path(args.out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)
    (out_dir / "finnshare-sbom.json").write_text(
        json.dumps(sbom, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

    lines = [
        "# FinnShare license inventory",
        "",
        "Generated by `tools/generate-sbom.py`. This is not legal advice; check",
        "license and linking questions before a public distribution.",
        "",
        "## Application and external engines (pinned)",
        "",
        "| Component | Version/commit | License | Role |",
        "|---|---|---|---|",
    ]
    for c in components:
        if c["type"] == "python-dependency":
            continue
        lines.append(f"| {c['name']} | {c.get('version', '')} | {c['license']} | "
                     f"{c.get('role', c['type'])} |")
    lines += ["", "## Python dependencies (installed environment)", "",
              "| Package | Version | License from metadata |", "|---|---|---|"]
    for c in components:
        if c["type"] == "python-dependency":
            lines.append(f"| {c['name']} | {c['version']} | {c['license']} |")
    lines += ["", "Machine-readable version: `sbom/finnshare-sbom.json`.", ""]
    (ROOT / "docs" / "LICENSE-INVENTORY.md").write_text("\n".join(lines), encoding="utf-8")
    print(f"wrote {out_dir / 'finnshare-sbom.json'} and docs/LICENSE-INVENTORY.md "
          f"({len(components)} components)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
