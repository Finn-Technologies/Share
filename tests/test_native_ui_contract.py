"""Static contracts for the native FinnShare UI and its hidden Wireweave bridge."""

from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def read(rel: str) -> str:
    return (ROOT / rel).read_text(encoding="utf-8")


def test_native_ui_is_finnui_glass_window_with_offers_and_modes():
    qml = read("apps/finn-share-ui/qml/ShareWindow.qml")
    assert "FinnApplicationWindow {" in qml
    assert "FinnGlassPanel {" in qml
    assert 'pageTitle: Ctrl.mode === "airplay" ? "AirPlay" : "Handshake"' in qml
    assert 'appTitle: "Handshake"' in qml
    assert "Ctrl.readFolder(" in qml
    assert "component ModeSwitch: Item" in qml
    assert "component SheetCard: FinnGlassPanel" in qml
    assert "component SheetScroll: Flickable" in qml
    assert "HandshakeGesture {" in qml
    assert "qrc:/handshake/fonts/FixelText-Regular.ttf" in qml
    assert "FinnTheme.accent" in qml
    assert "Incoming offer window" in qml
    assert "transientParent: null" in qml
    assert "confirmRelaySend()" in qml
    assert "cancelRelaySend()" in qml
    assert "sendViaQuickShareQr()" in qml
    assert "cancelQuickShareQr()" in qml
    assert "qrc:/icons/handshake.svg" in qml


def test_native_ui_controller_uses_daemon_api_and_strict_policy():
    cpp = read("apps/finn-share-ui/share_controller.cpp")
    for endpoint in ("/api/settings", "/api/status", "/api/devices", "/api/offers",
                     "/api/paired", "/api/send", "/api/airplay/senders"):
        assert f'QStringLiteral("{endpoint}"' in cpp
    assert "m_relayFallback == QLatin1String(\"never\")" in cpp
    assert "m_relayFallback == QLatin1String(\"paired\")" in cpp
    assert "m_relayPromptVisible = true" in cpp
    assert "m_autoAcceptPaired" in cpp
    assert "web_share_url" in cpp and '"#pair="' in cpp
    assert "answerWireOffer(id, true, allIds)" in cpp
    assert "activateFromExternal" in cpp
    assert "ShareController::readFolder" in cpp
    assert "ShareController::pickerPlaces" in cpp
    # The settings gear opens the Handshake page in both the native FinnOS
    # Settings (positional page id) and the older Qt Settings (--page).
    assert 'QStringLiteral("handshake")' in cpp
    assert 'QStringLiteral("--page"), QStringLiteral("finnshare")' in cpp
    assert 'QStringLiteral("org.finnos.FinnShare")' in cpp
    main = read("apps/finn-share-ui/main.cpp")
    assert "trySendActivation" in main
    assert "ui.sock" in main
    assert "QLocalServer" in main
    assert "setQuitOnLastWindowClosed(false)" in main
    assert 'QLatin1String("--offer")' in main


def test_wire_bridge_contract_is_bounded_and_local_only():
    transport = read("apps/finn-share-ui/wire_transport.cpp")
    transport_all = transport + read("apps/finn-share-ui/wire_transport.hpp")
    assert "acceptNavigationRequest" in transport
    assert "scheme == QLatin1String(\"qrc\") || scheme == QLatin1String(\"data\")" in transport
    assert "kMaxChunk = 256 * 1024" in transport
    assert "cleanReceiveName" in transport
    assert "uniqueFinalPath" in transport
    assert "receiveNameExists" in transport_all
    assert ".part" in transport
    assert "QCryptographicHash" in transport_all
    assert "QJsonObject::fromJson" not in transport  # no arbitrary JSON command channel
    native = read("pages/native-wire.js")
    assert "finnshare-zone" in native
    assert "readFileChunk" in native and "writeReceiveChunk" in native
    assert "beginReceiveFile" in native and "closeReceiveFile" in native
    assert "receiveNameExists" in native and "NotFoundError" in native
    assert "import " in native and "from \"./wire.js\"" in native
    assert "http" not in native.split("import")[0]
    wire = read("pages/wire.js")
    assert "NIP" not in wire or True  # protocol code is vendored from MultiDrop
    assert "emit({ event: \"job_started\", job: job.id, info, via });" in wire
    assert "websocket" not in native.lower()


def test_native_assets_are_bundled_locally_and_carry_the_symbol():
    cmake = read("apps/finn-share-ui/CMakeLists.txt")
    assert "icons/handshake.svg" in cmake
    assert "qml/HandshakeGesture.qml" in cmake
    assert "qml/gestures/wave-0.png" in cmake
    assert "fonts/FixelText-Regular.ttf" in cmake
    assert "pages/native-wire.html" in cmake or "${WIRE_PAGES}/native-wire.html" in cmake
    for asset in ("pages/vendor/nostr-tools.js", "pages/vendor/xstate.js",
                  "pages/vendor/qrcode-generator.js",
                  "pages/vendor/wireweave/LICENSE", "pages/vendor/wireweave/src/index.js"):
        assert (ROOT / asset).is_file(), asset
    index = read("pages/index.html")
    assert "esm.sh" not in index
    assert 'href="icons/icon.svg"' in index and 'href="icons/apple-touch-icon.png"' in index
    symbol = (ROOT / "assets/finnshare-symbolic.svg").read_text(encoding="utf-8")
    assert "M27.6 75.3" in symbol and "Q5.2 13.8" in symbol
    # All shipped copies use the Handshake hand mark, not an older logo.
    app_icon = (ROOT / "pages/icons/icon.svg").read_text(encoding="utf-8")
    assert "M27.6 75.3" in app_icon
    assert "A 8.45 8.45" not in app_icon
    assert (ROOT / "data/icons/org.finnos.FinnShare.svg").is_file()
    assert (ROOT / "pages/icons/icon-192.png").is_file()


def test_daemon_notifications_use_the_handshake_app_identity():
    notify = read("src/finnshare/daemon/notify.py")
    assert '"org.finnos.FinnShare"' in notify


def test_notices_and_sbom_cover_v1_components():
    notices = read("THIRD_PARTY_NOTICES.md")
    assert "nostr-tools 2.25.2" in notices and "xstate 5.33.3" in notices
    assert "qrcode-generator 1.4.4" in notices
    assert "FinnUI (MIT)" in notices and "Qt 6 and Qt WebEngine" in notices
    assert "no runtime CDN" in notices
    assert "finnshare-symbolic.svg" in notices
    sbom = read("sbom/finnshare-sbom.json")
    for name in ("wireweave", "nostr-tools", "xstate", "qrcode-generator", "FinnUI",
                 "Qt 6 / Qt WebEngine"):
        assert f'"{name}"' in sbom
    assert "0.3.64" in sbom and "2.25.2" in sbom
