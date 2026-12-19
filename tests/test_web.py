"""The browser edition in pages/: everything the page, the manifest and the
service worker refer to is there, and CI publishes it."""

import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PAGES = ROOT / "pages"


def test_manifest_icons_exist():
    manifest = json.loads((PAGES / "manifest.webmanifest").read_text(encoding="utf-8"))
    assert manifest["start_url"] == manifest["scope"] == "./"
    assert manifest["display"] == "standalone"
    sizes = {icon["sizes"] for icon in manifest["icons"]}
    assert {"192x192", "512x512"} <= sizes
    assert any(icon.get("purpose") == "maskable" for icon in manifest["icons"])
    for icon in manifest["icons"]:
        assert (PAGES / icon["src"]).is_file(), icon["src"]


def test_page_links_exist():
    html = (PAGES / "index.html").read_text(encoding="utf-8")
    for ref in re.findall(r'(?:href|src)="([^"#:]+)"', html):
        assert ref == "./" or (PAGES / ref).is_file(), ref


def test_service_worker_shell_exists():
    sw = (PAGES / "sw.js").read_text(encoding="utf-8")
    shell = json.loads(re.search(r"const SHELL = (\[.*?\]);", sw).group(1))
    for path in shell:
        assert path == "./" or (PAGES / path).is_file(), path


def test_pre_production_workflow_skips_legacy_pages_publish():
    workflow = (ROOT / ".github" / "workflows" / "build.yml").read_text(encoding="utf-8")
    for job in ("pages:", "web:", "apt-repo:"):
        assert f"\n  {job}" not in workflow, job


def test_web_page_pairs_with_desktop_clients():
    html = (PAGES / "index.html").read_text(encoding="utf-8")
    app = (PAGES / "app.js").read_text(encoding="utf-8")
    wire = (PAGES / "wire.js").read_text(encoding="utf-8")
    native = (PAGES / "native-wire.js").read_text(encoding="utf-8")
    assert "Handshake desktop app" in html
    assert 'id="pair-show"' in html and 'id="pair-code"' in html
    assert "#pair=" in app
    assert "pair:" in wire and 'role === "host"' in wire
    assert 'from "./wire.js"' in native


def test_pages_workflow_publishes_the_browser_app():
    path = ROOT / ".github" / "workflows" / "pages.yml"
    workflow = path.read_text(encoding="utf-8")
    assert "pages: write" in workflow
    assert "submodules: recursive" in workflow
    assert "actions/upload-pages-artifact" in workflow
    assert "path: pages" in workflow
    assert "actions/deploy-pages" in workflow


def test_web_design_is_flat_and_supports_device_icons_and_drag_drop():
    css = (PAGES / "style.css").read_text(encoding="utf-8")
    app = (PAGES / "app.js").read_text(encoding="utf-8")
    wire = (PAGES / "wire.js").read_text(encoding="utf-8")
    html = (PAGES / "index.html").read_text(encoding="utf-8")
    assert "gradient" not in css.lower()
    assert "deviceKind" in wire and "LOCAL_KIND" in wire
    assert "DEVICE_ICONS" in app and "open-files" in html
    assert "drop-view" in html and "filesFromDrop" in app and "showDropView" in app
    assert 'kind: kindOf(pk)' in wire


def test_daemon_web_is_flat_and_pair_page_has_no_inline_style():
    web = ROOT / "src" / "finnshare" / "daemon" / "web"
    css = (web / "style.css").read_text(encoding="utf-8")
    pair = (web / "pair.html").read_text(encoding="utf-8")
    index = (web / "index.html").read_text(encoding="utf-8")
    assert "gradient" not in css.lower()
    assert "backdrop-filter" not in css.lower()
    assert 'style="' not in pair
    assert 'style="' not in index
    assert "FixelText-Regular.woff2" in css
    assert "Handshake" in pair and "Handshake" in index
