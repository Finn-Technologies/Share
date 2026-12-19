import QtQuick
import QtQuick.Window
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Shapes
import FinnUI 1.0

FinnApplicationWindow {
    id: win

    width: (FinnLaunchWidth > 0 ? FinnLaunchWidth : 720)
    height: (FinnLaunchHeight > 0 ? FinnLaunchHeight : 640)
    minimumWidth: 440
    minimumHeight: 480
    readonly property bool pairOnlyLaunch: Ctrl.startAction === "pair-show" || Ctrl.startAction === "pair-enter"
    property bool pairOnly: pairOnlyLaunch
    visible: !pairOnlyLaunch
    appTitle: "Handshake"
    pageTitle: Ctrl.mode === "airplay" ? "AirPlay" : "Handshake"
    fullBleedContent: true
    windowContentColor: FinnTheme.tile
    navItems: []
    showSidebarSearch: false

    readonly property bool english: (Qt.locale().name || "").toLowerCase().indexOf("en") === 0
    function tr(de, en) { return english ? en : de }

    FontLoader { id: fixelTextRegular; source: "qrc:/handshake/fonts/FixelText-Regular.ttf" }
    FontLoader { id: fixelTextMedium; source: "qrc:/handshake/fonts/FixelText-Medium.ttf" }
    FontLoader { id: fixelTextSemiBold; source: "qrc:/handshake/fonts/FixelText-SemiBold.ttf" }
    FontLoader { id: fixelDisplayMedium; source: "qrc:/handshake/fonts/FixelDisplay-Medium.otf" }
    FontLoader { id: fixelDisplaySemiBold; source: "qrc:/handshake/fonts/FixelDisplay-SemiBold.otf" }
    readonly property string textFont: fixelTextRegular.status === FontLoader.Ready ? fixelTextRegular.name : FinnTheme.fontFamily
    readonly property string displayFont: fixelDisplayMedium.status === FontLoader.Ready ? fixelDisplayMedium.name : FinnTheme.fontFamily
    readonly property bool reducedMotion: FinnTheme.reducedMotion
    readonly property bool compactWidth: win.width < 466
    readonly property bool compactHeight: win.height < 600
    readonly property bool tinyHeight: win.height < 570
    readonly property real pickerSide: win.compactWidth ? 15 : 24
    readonly property int pickerTop: (win.compactWidth && win.tinyHeight) ? 2 : 6
    readonly property int pickerSpacing: (win.compactWidth && win.tinyHeight) ? 4 : ((win.compactWidth || win.compactHeight) ? 8 : 13)
    readonly property int fileHeadHeight: (win.compactWidth && win.tinyHeight) ? 52 : ((win.compactWidth || win.compactHeight) ? 54 : 66)
    readonly property real orbitPeerOffset: (win.compactWidth || win.compactHeight)
        ? ((win.compactWidth && win.tinyHeight) ? 21 : 24) : 26
    readonly property real sheetPadX: win.compactWidth ? 13 : 25
    readonly property int sheetPadTop: win.compactWidth ? 31 : 32
    readonly property int sheetPadBottom: win.compactWidth ? 20 : 25

    property string deviceFilter: ""
    property string pairingMode: "choose"
    property bool pairingOpen: false
    property bool browserOpen: false
    property string joinCode: ""
    property bool dragActive: false
    property var offerSelection: ({})
    property string lastOfferId: ""
    property bool filesExpanded: false
    property var selectedDeviceKeys: []
    property string sharePhase: "compose"
    property string sendSummary: ""
    property string sendTargets: ""
    property var jobStates: ({})
    property bool pickerOpen: false
    property bool pickerFolderMode: false
    property string pickerPath: ""
    property string pickerParent: ""
    property string pickerError: ""
    property string pickerFilter: ""
    property var pickerEntries: []
    property var pickerSelection: ({})
    property var pickerPlaces: []
    property bool discovering: false
    property bool manyMode: false
    property bool searchOpen: false
    property string copiedValue: ""
    property string lastMode: "share"
    property real pageShift: 0
    property bool sendPending: false
    property bool browserStarting: false
    property bool pendingPairStart: false

    readonly property bool browserPopupVisible: win.browserOpen &&
        !!Ctrl.browserShare && String(Ctrl.browserShare.url || "").length > 0
    readonly property bool anyPopupVisible: Ctrl.relayPromptVisible || win.pairingOpen ||
        win.browserPopupVisible || Ctrl.qrSendActive || win.pickerOpen
    readonly property color sheetFill: FinnTheme.dark ? FinnTheme.tile : "#FFFFFF"
    readonly property color glassFill: FinnTheme.withAlpha(FinnTheme.dark ? "#111622" : "#FFFFFF",
        FinnTheme.dark ? 0.78 : 0.84)
    readonly property color sheetBorder: FinnTheme.dark
        ? FinnTheme.withAlpha("#FFFFFF", 0.14)
        : FinnTheme.withAlpha("#0F141A", 0.08)
    readonly property color popupFill: FinnTheme.dark
        ? FinnTheme.withAlpha("#171B24", 0.96)
        : FinnTheme.withAlpha("#FFFFFF", 0.97)

    Timer {
        id: discoverTimer
        interval: 1410
        onTriggered: win.discovering = false
    }
    Timer {
        id: copiedTimer
        interval: 1800
        onTriggered: win.copiedValue = ""
    }
    Timer {
        id: sendPendingTimer
        interval: 6000
        onTriggered: {
            if (win.sendPending && !Ctrl.activeTransfers && win.sharePhase === "sending") {
                win.sendPending = false
                win.sharePhase = "compose"
            }
        }
    }
    ParallelAnimation {
        id: pageSwitchAnim
        NumberAnimation {
            target: pageArea
            property: "opacity"
            from: 0.55
            to: 1
            duration: 160
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: win
            property: "pageShift"
            from: 4
            to: 0
            duration: 160
            easing.type: Easing.OutCubic
        }
    }

    function fileCountLabel(n) {
        const count = Number(n || 0)
        return count + " " + (count === 1 ? tr("Datei", "file") : tr("Dateien", "files"))
    }

    function formatBytes(n) {
        const v = Number(n || 0)
        if (v < 1024) return v + " B"
        if (v < 1024 * 1024) return (v / 1024).toFixed(1) + " KB"
        if (v < 1024 * 1024 * 1024) return (v / 1024 / 1024).toFixed(1) + " MB"
        return (v / 1024 / 1024 / 1024).toFixed(2) + " GB"
    }

    function filteredDevices() {
        const list = Ctrl.devices || []
        const q = deviceFilter.trim().toLowerCase()
        if (!q.length) return list
        return list.filter(d => {
            const badges = (d.badges || []).join(" ")
            const hay = (String(d.name || "") + " " + deviceKind(d) + " " + badges).toLowerCase()
            return hay.indexOf(q) >= 0
        })
    }

    function visibleOrbitDevices() {
        return filteredDevices().slice(0, 6)
    }

    function extraSelectedNames() {
        const first = visibleOrbitDevices()
        const names = []
        for (let i = 0; i < win.selectedDeviceKeys.length; ++i) {
            const key = win.selectedDeviceKeys[i]
            let visible = false
            for (let k = 0; k < first.length; ++k)
                if (first[k].key === key) visible = true
            if (visible) continue
            const all = filteredDevices()
            for (let k = 0; k < all.length; ++k)
                if (all[k].key === key) names.push(all[k].name || tr("Gerät", "device"))
        }
        return names
    }

    function browserQrSource() {
        return (Ctrl.browserShare && Ctrl.browserShare.qrSource) ? String(Ctrl.browserShare.qrSource) : ""
    }

    function jobProgress(job) {
        if (!job) return 0
        const size = Number(job.size || 0)
        if (size <= 0) return 0
        return Math.max(0, Math.min(1, Number(job.done || 0) / size))
    }

    function activeJob() {
        const list = Ctrl.jobs || []
        for (let i = 0; i < list.length; ++i)
            if (list[i].state === "running" || list[i].state === "waiting") return list[i]
        return list.length > 0 ? list[list.length - 1] : null
    }

    function scanJobs() {
        const list = Ctrl.jobs || []
        const map = Object.assign({}, jobStates)
        let finished = false
        let failed = false
        for (let i = 0; i < list.length; ++i) {
            const j = list[i]
            const prev = map[j.id]
            if (j.state !== prev) {
                // Background completion/failure arrives through finnshared's
                // native notifications; no custom notice window here.
                map[j.id] = j.state
            }
            if (j.state === "done") finished = true
            if (j.state === "failed") failed = true
        }
        jobStates = map
        if (win.sharePhase === "sending" && !Ctrl.activeTransfers) {
            if (list.length > 0) {
                win.sendPending = false
                sendPendingTimer.stop()
                if (finished || failed) win.sharePhase = failed && !finished ? "compose" : "sent"
            } else if (!win.sendPending) {
                win.sharePhase = "compose"
            }
        }
    }

    function deviceIcon(device) {
        const name = String(device && device.name || "").toLowerCase()
        if (name.indexOf("iphone") >= 0) return "smartphone"
        if (name.indexOf("ipad") >= 0 || name.indexOf("tab") >= 0) return "tablet"
        const text = ((device && device.badges) ? device.badges.join(" ") : "").toLowerCase()
        if (text.indexOf("quick") >= 0 || text.indexOf("android") >= 0) return "smartphone"
        if (text.indexOf("airdrop") >= 0 || text.indexOf("apple") >= 0 || text.indexOf("mac") >= 0) return "desktop"
        if (text.indexOf("windows") >= 0 || text.indexOf("desktop") >= 0) return "desktop"
        if (text.indexOf("airplay") >= 0 || text.indexOf("tv") >= 0) return "tv"
        if (text.indexOf("localsend") >= 0) return "tablet"
        if (name.indexOf("mac") >= 0 || name.indexOf("book") >= 0) return "desktop"
        if (name.indexOf("pc") >= 0 || name.indexOf("windows") >= 0) return "desktop"
        if (name.indexOf("ipad") >= 0 || name.indexOf("tab") >= 0) return "tablet"
        if (name.indexOf("tv") >= 0) return "tv"
        return "smartphone"
    }

    function deviceKind(device) {
        const name = String(device && device.name || "").toLowerCase()
        if (name.indexOf("iphone") >= 0) return "iPhone"
        if (name.indexOf("ipad") >= 0) return "iPad"
        if (name.indexOf("mac") >= 0) return "Mac"
        if (name.indexOf("pixel") >= 0 || name.indexOf("galaxy") >= 0) return "Android"
        if (name.indexOf("pc") >= 0) return "Windows"
        if (name.indexOf("tv") >= 0) return "TV"
        const badges = ((device && device.badges) ? device.badges.join(" ") : "").toLowerCase()
        if (badges.indexOf("quick") >= 0) return "Android"
        if (badges.indexOf("airdrop") >= 0) return "Apple"
        if (badges.indexOf("localsend") >= 0) return "LocalSend"
        return tr("In der Nähe", "Nearby")
    }

    function devicePaired(device) {
        if (!device) return false
        if (device.paired === true) return true
        const text = ((device.badges || []).join(" ") + " " + String(device.badge || "")).toLowerCase()
        return text.indexOf("pair") >= 0 || text.indexOf("gekoppelt") >= 0
    }

    function isDeviceSelected(key) { return selectedDeviceKeys.indexOf(key) >= 0 }

    function toggleDevice(key) {
        const list = selectedDeviceKeys.slice()
        const at = list.indexOf(key)
        if (at >= 0) list.splice(at, 1)
        else list.push(key)
        selectedDeviceKeys = list
        Ctrl.selectDevice(key)
    }

    function primaryTargetLabel() {
        const list = filteredDevices()
        if (selectedDeviceKeys.length === 1) {
            const key = selectedDeviceKeys[0]
            for (let i = 0; i < list.length; ++i)
                if (list[i].key === key) return list[i].name || tr("Gerät", "device")
        }
        if (selectedDeviceKeys.length > 1)
            return selectedDeviceKeys.length + " " + tr("Geräte", "devices")
        if (Ctrl.selectedDeviceKey) {
            for (let i = 0; i < list.length; ++i)
                if (list[i].key === Ctrl.selectedDeviceKey) return list[i].name || tr("Gerät", "device")
        }
        return ""
    }

    function sendSelected() {
        if ((Ctrl.selectedFiles || []).length === 0) { win.openPicker(false); return }
        let keys = selectedDeviceKeys.slice()
        if (keys.length === 0 && Ctrl.selectedDeviceKey) keys = [Ctrl.selectedDeviceKey]
        if (keys.length === 0) return
        const names = []
        const list = filteredDevices()
        for (let i = 0; i < keys.length; ++i)
            for (let k = 0; k < list.length; ++k)
                if (list[k].key === keys[i]) names.push(list[k].name || tr("Gerät", "device"))
        win.sendTargets = names.join(" · ")
        win.sendSummary = fileCountLabel((Ctrl.selectedFiles || []).length) + " · " + formatBytes(Ctrl.selectedBytes)
        win.sendPending = true
        sendPendingTimer.restart()
        win.sharePhase = "sending"
        for (let i = 0; i < keys.length; ++i) {
            Ctrl.selectDevice(keys[i])
            Ctrl.requestSend(keys[i])
        }
    }

    function refreshDiscovery() {
        win.discovering = true
        discoverTimer.restart()
        Ctrl.refreshDevices(true)
    }

    function selectedOfferIds(offer) {
        if (!offer) return []
        const ids = []
        for (let i = 0; i < offer.files.length; ++i) {
            const f = offer.files[i]
            if (offerSelection[f.id] !== false) ids.push(f.id)
        }
        return ids
    }

    function toggleOfferFile(id, checked) {
        const next = Object.assign({}, offerSelection)
        next[id] = checked
        offerSelection = next
    }

    function pathsFromUrls(urls) {
        const out = []
        for (let i = 0; i < urls.length; ++i) {
            let s = String(urls[i])
            if (s.indexOf("file://") === 0) {
                try { s = decodeURIComponent(s.substring(7)) } catch (e) { s = s.substring(7) }
            }
            if (s.length && out.indexOf(s) < 0) out.push(s)
        }
        return out
    }

    function copyText(value) {
        const s = String(value || "")
        if (s.length === 0) return
        clipboardHelper.text = s
        clipboardHelper.selectAll()
        clipboardHelper.copy()
        win.copiedValue = s
        copiedTimer.restart()
    }

    function pairingStatusText(text) {
        const s = String(text || "")
        if (!s.length) return ""
        if (!win.english) return s
        return s
            .replace("Mit ", "Connected to ")
            .replace(" verbunden; warte auf Bestätigung…", "; waiting for confirmation…")
            .replace(" möchte koppeln.", " wants to pair.")
            .replace("Code auf dem anderen Gerät eingeben.", "Enter the code on the other device.")
            .replace("Verbinde…", "Connecting…")
            .replace("Kopplung wird bestätigt…", "Confirming pairing…")
            .replace("Kopplung abgelehnt.", "Pairing declined.")
            .replace("Der Code ist abgelaufen. Erzeugen Sie einen neuen.", "The code expired. Generate a new one.")
            .replace("Verbindung zum anderen Gerät verloren.", "Connection to the other device lost.")
            .replace("Geräte sind gekoppelt.", "Devices are paired.")
            .replace(/^Gekoppelt mit (.+)\. Geräte bleiben in Ihrer Zone\.$/, "Paired with $1. Devices stay in your zone.")
    }

    function pairingLinked() {
        const text = String(Ctrl.pairingStatus || "")
        return text.indexOf("Gekoppelt") === 0 || text === "Geräte sind gekoppelt." || text.indexOf(" sind gekoppelt") >= 0
    }

    function localizedMessage(text) {
        const s = String(text || "")
        if (!s.length || !win.english) return s
        const exact = {
            "Zuerst Dateien auswählen.": "Choose files first.",
            "Dieses Gerät ist gerade offline.": "This device is offline right now.",
            "Ordner können über Internet-P2P nicht gesendet werden.": "Folders can't be sent over internet P2P.",
            "Der Internet-P2P-Transport ist noch nicht bereit.": "The internet P2P transport isn't ready yet.",
            "Relay-Fallback ist in den Einstellungen deaktiviert.": "Relay fallback is disabled in Settings.",
            "Relay-Fallback ist nur für gekoppelte Geräte erlaubt.": "Relay fallback is only allowed for paired devices.",
            "Übertragung wird gestartet…": "Starting transfer…",
            "Übertragung läuft.": "Transfer in progress.",
            "Übertragung abgeschlossen.": "Transfer complete.",
            "Übertragung fehlgeschlagen.": "Transfer failed.",
            "Übertragung über verschlüsselte Relays…": "Sending via encrypted relays…",
            "Direkte P2P-Übertragung…": "Direct P2P transfer…",
            "Bitte den 6-stelligen Code des anderen Geräts eingeben.": "Enter the other device's 6-digit code.",
            "Gerät entfernt.": "Device removed.",
            "QR-Code scannen oder Kamera des Geräts öffnen.": "Scan the QR code or open the camera on the device.",
            "Gerät hat den QR-Code gescannt.": "The device scanned the QR code.",
            "AirPlay-Spiegelung wird verbunden…": "Connecting AirPlay mirroring…",
            "AirPlay-Spiegelung beendet.": "AirPlay mirroring ended.",
            "Audioausgabe auf AirPlay-Lautsprecher umgestellt.": "Audio output switched to AirPlay speaker.",
            "Audioausgabe auf diesen PC zurückgestellt.": "Audio output switched back to this PC.",
            "AirPlay-Empfänger gestartet.": "AirPlay receiver started.",
            "AirPlay-Empfänger gestoppt.": "AirPlay receiver stopped.",
            "Für Quick Share QR bitte Dateien statt Ordner auswählen.": "Choose files instead of folders for Quick Share QR.",
            "Weboberfläche konnte nicht geöffnet werden.": "Could not open the web interface.",
            "FinnOS-Einstellungen konnten nicht geöffnet werden.": "Could not open FinnOS Settings.",
            "Datei empfangen.": "File received."
        }
        if (exact[s]) return exact[s]
        return win.pairingStatusText(s)
            .replace(/^An (.+) gesendet\.$/, "Sent to $1.")
            .replace(/^Angebot abgelehnt: (.+)$/, "Offer declined: $1")
            .replace(/^(.+) empfangen\.$/, "$1 received.")
    }

    function placeLabel(id) {
        if (id === "home") return win.tr("Startseite", "Home")
        if (id === "desktop") return win.tr("Schreibtisch", "Desktop")
        if (id === "documents") return win.tr("Dokumente", "Documents")
        if (id === "downloads") return win.tr("Downloads", "Downloads")
        if (id === "pictures") return win.tr("Bilder", "Pictures")
        if (id === "music") return win.tr("Musik", "Music")
        if (id === "videos") return win.tr("Videos", "Videos")
        return win.tr("Dateisystem", "Filesystem")
    }
    function placeIcon(id) {
        if (id === "home") return "home-09"
        if (id === "desktop") return "desktop"
        if (id === "downloads") return "download"
        if (id === "pictures") return "image"
        if (id === "root") return "hard-drive"
        return "folder"
    }
    function loadPickerFolder(path) {
        const res = Ctrl.readFolder(String(path || ""))
        win.pickerPath = String(res.path || path || "")
        win.pickerParent = String(res.parent || win.pickerPath)
        win.pickerEntries = res.entries || []
        win.pickerError = String(res.error || "")
        win.pickerSelection = ({})
        win.pickerFilter = ""
    }
    function openPicker(folderMode) {
        win.pickerFolderMode = !!folderMode
        win.pickerPlaces = Ctrl.pickerPlaces()
        win.pickerSelection = ({})
        win.pickerFilter = ""
        win.pickerError = ""
        win.pickerOpen = true
        const start = win.pickerPlaces.length > 0 ? String(win.pickerPlaces[0].path || "") : ""
        win.loadPickerFolder(start)
    }
    function closePicker() {
        win.pickerOpen = false
        win.pickerFilter = ""
        win.pickerSelection = ({})
    }
    function pickerVisibleEntries() {
        const list = win.pickerEntries || []
        const q = win.pickerFilter.trim().toLowerCase()
        return list.filter(e => {
            if (win.pickerFolderMode && !e.isDir) return false
            if (q.length && String(e.name || "").toLowerCase().indexOf(q) < 0) return false
            return true
        })
    }
    function pickerSelectedPaths() {
        return Object.keys(win.pickerSelection).filter(k => win.pickerSelection[k])
    }
    function pickerSelectedCount() { return win.pickerSelectedPaths().length }
    function togglePickerEntry(entry) {
        if (!entry) return
        if (entry.isDir) { win.loadPickerFolder(entry.path); return }
        if (win.pickerFolderMode) return
        const next = Object.assign({}, win.pickerSelection)
        if (next[entry.path]) delete next[entry.path]
        else next[entry.path] = true
        win.pickerSelection = next
    }
    function confirmPicker() {
        if (win.pickerFolderMode) {
            if (win.pickerPath.length > 0) Ctrl.addPaths([win.pickerPath])
        } else {
            const paths = win.pickerSelectedPaths()
            if (paths.length > 0) Ctrl.addPaths(paths)
        }
        win.closePicker()
    }
    function prettifyPickerPath(path) {
        const s = String(path || "")
        const home = win.pickerPlaces.length > 0 ? String(win.pickerPlaces[0].path || "") : ""
        if (home.length > 0 && (s === home || s.indexOf(home + "/") === 0))
            return "~" + s.substring(home.length)
        return s
    }

    function startPairingShow() {
        if (Ctrl.wireReady) {
            win.pendingPairStart = false
            Ctrl.startWirePairing()
        } else {
            win.pendingPairStart = true
        }
    }
    function openPairingShow() {
        win.pairingOpen = true
        win.pairingMode = "show"
        win.startPairingShow()
    }
    function openPairingEnter() {
        win.pendingPairStart = false
        win.pairingOpen = true
        win.pairingMode = "enter"
        win.joinCode = ""
    }
    function enterPairOnly(mode) {
        win.pairOnly = true
        win.visible = false
        win.pairingOpen = true
        win.pairingMode = mode
        if (mode === "show") {
            win.startPairingShow()
        } else {
            win.pendingPairStart = false
            win.joinCode = ""
            if (Ctrl.pairingActive) Ctrl.cancelWirePairing()
        }
    }
    function openPairingChoose() {
        win.pairingOpen = true
        win.pairingMode = "show"
        win.startPairingShow()
    }
    function closePopups() {
        if (win.pickerOpen) { win.closePicker(); return }
        if (Ctrl.qrSendActive) { Ctrl.cancelQuickShareQr(); return }
        if (win.browserOpen) { win.browserOpen = false; win.browserStarting = false; return }
        if (win.pairingOpen) {
            win.closePairing()
            if (Ctrl.pairingActive) Ctrl.cancelWirePairing()
            return
        }
        if (Ctrl.relayPromptVisible) { Ctrl.cancelRelaySend(); return }
    }
    function closePairing() {
        win.pairingOpen = false
        win.pairingMode = "choose"
        win.pendingPairStart = false
        win.joinCode = ""
        if (win.pairOnly) {
            win.pairOnly = false
            Qt.quit()
        }
    }

    onClosing: function(close) {
        if (Ctrl.activeTransfers || Ctrl.offers.length > 0) {
            close.accepted = false
            win.visible = false
            Ctrl.setBackgroundNotice(true)
        } else {
            Qt.quit()
        }
    }

    function maybeQuitOfferOnly() {
        if (Ctrl.offerOnly && Ctrl.offersLoaded && Ctrl.offers.length === 0) Qt.quit()
    }

    function quitIfBackgroundFinished() {
        if (win.visible) return
        if (Ctrl.activeTransfers || Ctrl.offers.length > 0) return
        if (Ctrl.backgroundNotice) Qt.quit()
    }

    Component.onCompleted: {
        if (Ctrl.offerOnly) win.visible = false
        if (win.pairOnlyLaunch) win.enterPairOnly(Ctrl.startAction === "pair-enter" ? "enter" : "show")
    }

    Connections {
        target: Ctrl
        function onToast(message, severity) {
            if (message.length === 0) return
            const tone = severity || "info"
            if (win.anyPopupVisible) return
            if (win.visible && (win.sharePhase === "sending" || win.sharePhase === "sent") &&
                tone !== "error" && tone !== "warning") return
            if (!win.visible) {
                Ctrl.notifyNative(win.tr("Handshake", "Handshake"), win.localizedMessage(message), tone)
                return
            }
            win.showToast(win.localizedMessage(message), tone)
        }
        function onCloseAfterBackgroundWork() {
            if (!win.visible) Qt.quit()
        }
        function onActivationRequested(mode, paths) {
            if (mode === "pair-show" || mode === "pair-enter") {
                if (win.visible && !win.pairOnly) {
                    win.requestActivate()
                    if (mode === "pair-show") win.openPairingShow()
                    if (mode === "pair-enter") win.openPairingEnter()
                } else if (!Ctrl.offerOnly) {
                    win.enterPairOnly(mode === "pair-show" ? "show" : "enter")
                }
                return
            }
            if (!Ctrl.offerOnly) {
                win.pairOnly = false
                win.visible = true
                win.requestActivate()
            }
        }
        function onOfferOnlyChanged() { if (Ctrl.offerOnly) win.visible = false }
        function onChanged() {
            if (win.pendingPairStart && Ctrl.wireReady) {
                win.pendingPairStart = false
                if (win.pairingOpen && win.pairingMode === "show" && !Ctrl.pairingActive)
                    Ctrl.startWirePairing()
            }
            win.maybeQuitOfferOnly()
            win.scanJobs()
            if (Ctrl.mode !== win.lastMode) {
                win.lastMode = Ctrl.mode
                if (!win.reducedMotion) pageSwitchAnim.restart()
            }
            if (Ctrl.pairingActive && !win.pairingOpen) {
                win.pairingOpen = true
                win.pairingMode = Ctrl.pairingRole === "joiner" ? "enter" : "show"
            }
            const browserUrl = (Ctrl.browserShare && Ctrl.browserShare.url) ? String(Ctrl.browserShare.url) : ""
            if (browserUrl.length > 0 && win.browserStarting) {
                win.browserOpen = true
                win.browserStarting = false
            } else if (browserUrl.length === 0) {
                win.browserStarting = false
            }
            const keys = []
            const list = Ctrl.devices || []
            for (let i = 0; i < win.selectedDeviceKeys.length; ++i) {
                for (let k = 0; k < list.length; ++k) {
                    if (list[k].key === win.selectedDeviceKeys[i]) { keys.push(win.selectedDeviceKeys[i]); break }
                }
            }
            if (keys.length !== win.selectedDeviceKeys.length) win.selectedDeviceKeys = keys
        }
    }

    Shortcut {
        sequences: ["Escape"]
        enabled: win.anyPopupVisible
        onActivated: win.closePopups()
    }

    component MediaRow: Item {
        id: mediaRow
        property string iconName: "tv"
        property string title: ""
        property string subtitle: ""
        property string actionText: ""
        property bool actionEnabled: true
        property bool actionPrimary: false
        property bool showDivider: false
        signal actionClicked()
        width: parent ? parent.width : 360
        height: 64
        Rectangle {
            visible: mediaRow.showDivider
            anchors.top: parent.top
            width: parent.width
            height: 1
            color: FinnTheme.hair
        }
        Row {
            anchors.fill: parent
            spacing: 14
            FinnSquircle {
                width: 42
                height: 42
                radius: 13
                anchors.verticalCenter: parent.verticalCenter
                color: FinnTheme.surfaceInput
                borderWidth: 0
                specularRim: false
                FinnIcon {
                    anchors.centerIn: parent
                    name: mediaRow.iconName
                    size: 20
                    tint: FinnTheme.ink
                }
            }
            Column {
                width: Math.max(0, parent.width - 42 - 14 - actionButton.width - 14)
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2
                Text {
                    width: parent.width
                    text: mediaRow.title
                    color: FinnTheme.ink
                    font.family: win.textFont
                    font.pixelSize: 14
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                }
                Text {
                    width: parent.width
                    text: mediaRow.subtitle
                    color: FinnTheme.dim
                    font.family: win.textFont
                    font.pixelSize: 12
                    elide: Text.ElideRight
                }
            }
            FinnButton {
                id: actionButton
                visible: mediaRow.actionText.length > 0
                text: mediaRow.actionText
                variant: mediaRow.actionPrimary ? "primary" : "secondary"
                enabled: mediaRow.actionEnabled
                height: 34
                implicitHeight: 34
                radius: 17
                anchors.verticalCenter: parent.verticalCenter
                onClicked: mediaRow.actionClicked()
            }
        }
    }

    component HandIcon: Item {
        id: handRoot
        property int size: 24
        property color tint: FinnTheme.ink
        width: size
        height: size
        Image {
            anchors.fill: parent
            source: "qrc:/icons/handshake.svg"
            sourceSize.width: Math.max(24, Math.round(handRoot.size * 2))
            sourceSize.height: Math.max(24, Math.round(handRoot.size * 2))
            fillMode: Image.PreserveAspectFit
            smooth: true
            layer.enabled: true
            layer.effect: MultiEffect {
                autoPaddingEnabled: false
                colorization: 1.0
                colorizationColor: handRoot.tint
                brightness: 1.0
            }
        }
    }

    component TextLink: Item {
        id: linkRoot
        property string label: ""
        property string iconName: ""
        property int iconSize: 15
        property bool trailingArrow: false
        property bool compact: false
        property bool accentTone: false
        signal clicked()
        readonly property color tone: hover.hovered ? FinnTheme.ink : (accentTone ? FinnTheme.accent : FinnTheme.dim)
        width: linkRow.implicitWidth
        height: compact ? 22 : 30

        Row {
            id: linkRow
            anchors.centerIn: parent
            spacing: compact ? 5 : 6
            FinnIcon {
                visible: linkRoot.iconName.length > 0
                name: linkRoot.iconName
                size: linkRoot.iconSize
                tint: linkRoot.tone
                anchors.verticalCenter: parent.verticalCenter
            }
            Text {
                text: linkRoot.label
                color: linkRoot.tone
                font.family: win.textFont
                font.pixelSize: linkRoot.compact ? 12 : 13
                font.weight: Font.Medium
                anchors.verticalCenter: parent.verticalCenter
            }
            FinnIcon {
                visible: linkRoot.trailingArrow
                name: "arrow-right"
                size: 12
                tint: linkRoot.tone
                anchors.verticalCenter: parent.verticalCenter
            }
        }
        MouseArea {
            id: hover
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: linkRoot.clicked()
        }
    }

    component SheetScroll: Flickable {
        id: scroll
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height
        contentWidth: width
        ScrollBar.vertical: ScrollBar {
            id: bar
            policy: ScrollBar.AsNeeded
            visible: scroll.contentHeight > scroll.height + 1
            width: 6
            opacity: 1
            contentItem: Rectangle {
                implicitWidth: 6
                implicitHeight: 6
                radius: 3
                color: FinnTheme.withAlpha(FinnTheme.ink, 0.42)
            }
            background: Item {}
        }
    }

    component SheetCard: FinnGlassPanel {
        id: card
        property bool shown: false
        visible: shown
        opacity: shown ? 1 : 0
        scale: shown ? 1 : 0.95
        radius: 24
        fillColor: win.sheetFill
        borderColor: win.sheetBorder
        borderWidth: 1
        outerShadow: true
        backdropBlur: false
        Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
        Behavior on scale {
            enabled: !win.reducedMotion
            NumberAnimation { duration: 240; easing.type: Easing.OutBack; easing.overshoot: 1.12 }
        }
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }
    }

    component SheetTitle: Text {
        width: parent ? parent.width : 0
        horizontalAlignment: Text.AlignHCenter
        color: FinnTheme.ink
        font.family: win.displayFont
        font.pixelSize: 22
        font.weight: Font.DemiBold
        font.letterSpacing: -0.7
        wrapMode: Text.Wrap
    }

    component SheetNote: Text {
        width: parent ? parent.width : 0
        horizontalAlignment: Text.AlignHCenter
        color: FinnTheme.dim
        font.family: win.textFont
        font.pixelSize: 13
        lineHeight: 1.35
        wrapMode: Text.Wrap
    }

    component SheetClose: FinnIconButton {
        iconName: "x"
        buttonSize: 32
        iconSize: 15
        radius: 16
        tooltipText: win.tr("Dialog schließen", "Close dialog")
    }

    component PairSheetColumn: Column {
        id: pairCol
        spacing: 0
        function focusCode() { codeInput.forceActiveFocus() }

        SheetTitle {
            visible: Ctrl.pairingRequestName.length === 0 && !win.pairingLinked()
            text: win.tr("Mit Code verbinden", "Connect with code")
        }
        Item {
            visible: Ctrl.pairingRequestName.length === 0 && !win.pairingLinked()
            width: parent.width
            height: 22
        }
        SheetNote {
            visible: Ctrl.pairingRequestName.length === 0 && !win.pairingLinked()
            text: win.tr("Für Geräte, die sich nicht automatisch in der Nähe finden. Handshake Web im Browser nutzt denselben Code.",
                         "For devices that do not find each other nearby automatically. Handshake Web in a browser uses the same code.")
        }

        Item {
            visible: Ctrl.pairingRequestName.length === 0 && !win.pairingLinked()
            width: parent.width
            height: 57
            Rectangle {
                x: (parent.width - width) / 2
                y: 18
                width: 250
                height: 39
                radius: 19.5
                color: FinnTheme.surfaceInput
                border.color: FinnTheme.hair
                border.width: 1
                Rectangle {
                    x: (win.pairingMode === "enter") ? 4 + (parent.width - 9) / 2 + 1 : 4
                    y: 4
                    width: (parent.width - 9) / 2
                    height: 31
                    radius: 15.5
                    color: FinnTheme.tile
                    border.color: FinnTheme.hair
                    border.width: 1
                    Behavior on x {
                        enabled: !win.reducedMotion
                        NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
                    }
                }
                Row {
                    anchors.fill: parent
                    anchors.margins: 4
                    spacing: 1
                    Item {
                        width: (parent.width - 1) / 2
                        height: 31
                        Text {
                            anchors.centerIn: parent
                            text: win.tr("Code anzeigen", "Show code")
                            color: win.pairingMode === "enter" ? FinnTheme.dim : FinnTheme.ink
                            font.family: win.textFont
                            font.pixelSize: 13
                            font.weight: Font.Medium
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                win.pairingMode = "show"
                                Ctrl.startWirePairing()
                            }
                        }
                    }
                    Item {
                        width: (parent.width - 1) / 2
                        height: 31
                        Text {
                            anchors.centerIn: parent
                            text: win.tr("Code eingeben", "Enter code")
                            color: win.pairingMode === "enter" ? FinnTheme.ink : FinnTheme.dim
                            font.family: win.textFont
                            font.pixelSize: 13
                            font.weight: Font.Medium
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                win.pendingPairStart = false
                                win.pairingMode = "enter"
                                win.joinCode = ""
                                if (Ctrl.pairingActive) Ctrl.cancelWirePairing()
                            }
                        }
                    }
                }
            }
        }

        Column {
            visible: Ctrl.pairingRequestName.length > 0
            width: parent.width
            spacing: 0
            HandshakeGesture {
                width: 190
                height: 146
                anchors.horizontalCenter: parent.horizontalCenter
                pose: "receive"
                loop: true
                ink: FinnTheme.ink
                motionEnabled: !win.reducedMotion
            }
            Item { width: 1; height: 12 }
            SheetTitle {
                text: win.tr(Ctrl.pairingRequestName + " koppeln?", "Pair " + Ctrl.pairingRequestName + "?")
            }
            Item { width: 1; height: 8 }
            SheetNote {
                text: Ctrl.pairingCode.length >= 6
                    ? win.tr("Auf beiden Geräten muss " + Ctrl.pairingCode.substring(0, 3) + " " + Ctrl.pairingCode.substring(3) + " stehen.",
                             "Both devices must show " + Ctrl.pairingCode.substring(0, 3) + " " + Ctrl.pairingCode.substring(3) + ".")
                    : win.tr("Bestätige die Kopplung auf beiden Geräten.", "Confirm pairing on both devices.")
            }
            Item { width: 1; height: 20 }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 9
                FinnButton {
                    text: win.tr("Ablehnen", "Decline")
                    variant: "secondary"
                    height: 42
                    implicitHeight: 42
                    radius: 21
                    onClicked: Ctrl.answerWirePairing(false)
                }
                FinnButton {
                    text: win.tr("Koppeln", "Pair")
                    variant: "primary"
                    height: 42
                    implicitHeight: 42
                    radius: 21
                    onClicked: Ctrl.answerWirePairing(true)
                }
            }
        }

        Column {
            visible: Ctrl.pairingRequestName.length === 0 && !win.pairingLinked() && win.pairingMode !== "enter"
            width: parent.width
            spacing: 0
            Item { width: 1; height: 16 }
            QrTile {
                visible: Ctrl.pairingQr.length > 0
                anchors.horizontalCenter: parent.horizontalCenter
                source: Ctrl.pairingQr
                qrSize: 158
            }
            Text {
                visible: Ctrl.pairingQr.length === 0
                width: parent.width
                topPadding: 24
                bottomPadding: 24
                horizontalAlignment: Text.AlignHCenter
                text: (!Ctrl.wireReady || Ctrl.pairingActive)
                    ? win.tr("Code wird erstellt …", "Creating code …")
                    : (Ctrl.lastMessage.length > 0
                        ? win.localizedMessage(Ctrl.lastMessage)
                        : win.tr("Code wird erstellt …", "Creating code …"))
                color: (Ctrl.wireReady && !Ctrl.pairingActive && Ctrl.lastMessage.length > 0) ? FinnTheme.danger : FinnTheme.dim
                font.family: win.textFont
                font.pixelSize: 13
                wrapMode: Text.Wrap
            }
            Item {
                visible: Ctrl.pairingCode.length >= 6
                width: parent.width
                height: 46
                Row {
                    anchors.centerIn: parent
                    spacing: 4
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Ctrl.pairingCode.length >= 6
                            ? Ctrl.pairingCode.substring(0, 3) + " " + Ctrl.pairingCode.substring(3)
                            : Ctrl.pairingCode
                        color: FinnTheme.ink
                        font.family: win.displayFont
                        font.pixelSize: 32
                        font.weight: Font.DemiBold
                        font.letterSpacing: 1.5
                    }
                    FinnIconButton {
                        iconName: win.copiedValue === Ctrl.pairingCode ? "check" : "copy"
                        buttonSize: 38
                        iconSize: 16
                        radius: 19
                        anchors.verticalCenter: parent.verticalCenter
                        tooltipText: win.tr("Code kopieren", "Copy code")
                        onClicked: win.copyText(Ctrl.pairingCode)
                    }
                }
            }
            Text {
                visible: Ctrl.pairingStatus.length > 0 && Ctrl.pairingStatus !== "Code auf dem anderen Gerät eingeben."
                width: parent.width
                topPadding: 10
                horizontalAlignment: Text.AlignHCenter
                text: win.pairingStatusText(Ctrl.pairingStatus)
                color: FinnTheme.dim
                font.family: win.textFont
                font.pixelSize: 12
                wrapMode: Text.Wrap
            }
            Text {
                width: parent.width
                topPadding: 8
                horizontalAlignment: Text.AlignHCenter
                text: win.tr("Diesen Code in Handshake Web oder auf einem anderen Handshake-Gerät eingeben.",
                             "Enter this code in Handshake Web or on another Handshake device.")
                color: FinnTheme.dim
                font.family: win.textFont
                font.pixelSize: 12
                wrapMode: Text.Wrap
            }
            Item { width: 1; height: 18 }
            Item {
                width: parent.width
                height: 42
                Row {
                    anchors.centerIn: parent
                    spacing: 9
                    FinnButton {
                        text: win.tr("Neuer Code", "New code")
                        variant: "secondary"
                        height: 42
                        implicitHeight: 42
                        radius: 21
                        onClicked: win.startPairingShow()
                    }
                    FinnButton {
                        text: win.tr("Fertig", "Done")
                        variant: "primary"
                        height: 42
                        implicitHeight: 42
                        radius: 21
                        onClicked: {
                            win.closePairing()
                            if (Ctrl.pairingActive) Ctrl.cancelWirePairing()
                        }
                    }
                }
            }
        }

        Column {
            visible: Ctrl.pairingRequestName.length === 0 && !win.pairingLinked() && win.pairingMode === "enter"
            width: parent.width
            spacing: 0
            Item { width: 1; height: 18 }
            SheetNote {
                text: win.tr("Gib den sechsstelligen Code des anderen Geräts ein, auch von Handshake Web.",
                             "Enter the six-digit code from the other device, including Handshake Web.")
            }
            Item { width: 1; height: 16 }
            Item {
                width: 6 * 44 + 5 * 6
                height: 54
                anchors.horizontalCenter: parent.horizontalCenter
                Row {
                    spacing: 6
                    Repeater {
                        model: 6
                        delegate: Rectangle {
                            readonly property bool active: index === Math.min(5, win.joinCode.length)
                            width: 44
                            height: 54
                            radius: 13
                            color: active ? FinnTheme.tile : FinnTheme.surfaceInput
                            border.color: active ? FinnTheme.accent : FinnTheme.hair
                            border.width: active ? 1.5 : 1
                            Text {
                                anchors.centerIn: parent
                                text: win.joinCode.length > index ? win.joinCode.charAt(index) : ""
                                color: FinnTheme.ink
                                font.family: win.displayFont
                                font.pixelSize: 24
                                font.weight: Font.DemiBold
                            }
                        }
                    }
                }
                TextInput {
                    id: codeInput
                    anchors.fill: parent
                    opacity: 0.01
                    focus: win.pairingOpen && win.pairingMode === "enter"
                    maximumLength: 6
                    inputMethodHints: Qt.ImhDigitsOnly
                    text: win.joinCode
                    onTextChanged: {
                        const digits = text.replace(/[^0-9]/g, "").slice(0, 6)
                        if (digits !== win.joinCode) win.joinCode = digits
                        if (digits !== text) text = digits
                    }
                    onAccepted: if (win.joinCode.length === 6) Ctrl.joinWirePairing(win.joinCode)
                }
            }
            Text {
                visible: (Ctrl.pairingStatus.length > 0 && Ctrl.pairingStatus !== "Code auf dem anderen Gerät eingeben.") ||
                         Ctrl.lastMessage.length > 0
                width: parent.width
                topPadding: 12
                horizontalAlignment: Text.AlignHCenter
                text: (Ctrl.pairingStatus.length > 0 && Ctrl.pairingStatus !== "Code auf dem anderen Gerät eingeben.")
                    ? win.pairingStatusText(Ctrl.pairingStatus)
                    : win.localizedMessage(Ctrl.lastMessage)
                color: (Ctrl.pairingStatus.length > 0 && Ctrl.pairingStatus !== "Code auf dem anderen Gerät eingeben.")
                    ? FinnTheme.dim : FinnTheme.danger
                font.family: win.textFont
                font.pixelSize: 12
                wrapMode: Text.Wrap
            }
            Item { width: 1; height: 18 }
            Item {
                width: parent.width
                height: 42
                Row {
                    anchors.centerIn: parent
                    spacing: 9
                    FinnButton {
                        text: win.tr("Abbrechen", "Cancel")
                        variant: "secondary"
                        height: 42
                        implicitHeight: 42
                        radius: 21
                        onClicked: win.closePopups()
                    }
                    FinnButton {
                        text: win.tr("Verbinden", "Connect")
                        variant: "primary"
                        height: 42
                        implicitHeight: 42
                        radius: 21
                        enabled: win.joinCode.length === 6
                        onClicked: Ctrl.joinWirePairing(win.joinCode)
                    }
                }
            }
        }

        Column {
            visible: Ctrl.pairingRequestName.length === 0 && win.pairingLinked()
            width: parent.width
            spacing: 0
            HandshakeGesture {
                width: 190
                height: 146
                anchors.horizontalCenter: parent.horizontalCenter
                pose: "success"
                ink: FinnTheme.ink
                motionEnabled: !win.reducedMotion
            }
            Item { width: 1; height: 12 }
            SheetTitle {
                text: win.tr("Gerät gekoppelt", "Device paired")
            }
            Item { width: 1; height: 10 }
            SheetNote {
                text: win.pairingStatusText(Ctrl.pairingStatus)
            }
            Item { width: 1; height: 20 }
            FinnButton {
                anchors.horizontalCenter: parent.horizontalCenter
                text: win.tr("Fertig", "Done")
                variant: "primary"
                height: 42
                implicitHeight: 42
                radius: 21
                onClicked: win.closePopups()
            }
        }
    }

    component QrTile: Rectangle {
        id: qrRoot
        property string source: ""
        property real qrSize: 158
        width: qrSize
        height: qrSize
        radius: 12
        color: "#FFFFFF"
        Image {
            anchors.fill: parent
            anchors.margins: 8
            sourceSize.width: Math.max(16, (qrRoot.qrSize - 16) * 2)
            sourceSize.height: Math.max(16, (qrRoot.qrSize - 16) * 2)
            source: qrRoot.source
            fillMode: Image.PreserveAspectFit
            smooth: true
            mipmap: true
        }
    }

    component RadarGlyph: Shape {
        id: radarGlyph
        property color tint: FinnTheme.ink
        width: 17
        height: 17
        antialiasing: true
        layer.enabled: true
        layer.samples: 4
        ShapePath {
            strokeColor: radarGlyph.tint
            strokeWidth: 1.45
            capStyle: ShapePath.RoundCap
            fillColor: "transparent"
            PathAngleArc {
                centerX: radarGlyph.width / 2
                centerY: radarGlyph.height / 2
                radiusX: 6.8
                radiusY: 6.8
                startAngle: -10
                sweepAngle: 290
            }
        }
        ShapePath {
            strokeColor: radarGlyph.tint
            strokeWidth: 1.45
            capStyle: ShapePath.RoundCap
            fillColor: "transparent"
            PathAngleArc {
                centerX: radarGlyph.width / 2
                centerY: radarGlyph.height / 2
                radiusX: 4.1
                radiusY: 4.1
                startAngle: -10
                sweepAngle: 290
            }
        }
        ShapePath {
            strokeColor: radarGlyph.tint
            strokeWidth: 1.45
            capStyle: ShapePath.RoundCap
            fillColor: "transparent"
            startX: radarGlyph.width / 2
            startY: radarGlyph.height / 2
            PathLine {
                x: radarGlyph.width / 2 + 4.8
                y: radarGlyph.height / 2 - 4.8
            }
        }
        ShapePath {
            strokeWidth: 0
            fillColor: radarGlyph.tint
            PathAngleArc {
                centerX: radarGlyph.width / 2
                centerY: radarGlyph.height / 2
                radiusX: 1.55
                radiusY: 1.55
                startAngle: 0
                sweepAngle: 360
            }
        }
    }

    component EllipseRing: Shape {
        id: ring
        property color strokeColor: FinnTheme.hair
        property real strokeOpacity: 0.76
        antialiasing: true
        layer.enabled: true
        layer.samples: 4
        ShapePath {
            strokeColor: FinnTheme.withAlpha(ring.strokeColor, ring.strokeOpacity)
            strokeWidth: 1
            fillColor: "transparent"
            PathAngleArc {
                centerX: ring.width / 2
                centerY: ring.height / 2
                radiusX: Math.max(0, ring.width / 2 - 0.5)
                radiusY: Math.max(0, ring.height / 2 - 0.5)
                startAngle: 0
                sweepAngle: 360
            }
        }
    }

    component ModeSwitch: Item {
        id: modeSwitch
        readonly property bool streaming: Ctrl.mode === "airplay"
        readonly property real halfWidth: (width - 6) / 2
        width: 210
        height: 37
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: modeSwitch.streaming
            ? win.tr("Modus AirPlay", "AirPlay mode")
            : win.tr("Modus Teilen", "Share mode")
        Keys.onSpacePressed: Ctrl.mode = modeSwitch.streaming ? "share" : "airplay"
        Keys.onReturnPressed: Ctrl.mode = modeSwitch.streaming ? "share" : "airplay"
        Keys.onEnterPressed: Ctrl.mode = modeSwitch.streaming ? "share" : "airplay"

        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: FinnTheme.surfaceInput
            border.color: FinnTheme.hair
            border.width: 1
        }
        Rectangle {
            id: modeThumb
            y: 3
            height: 31
            width: modeSwitch.halfWidth
            radius: 15.5
            color: FinnTheme.tile
            border.color: FinnTheme.hair
            border.width: 1
            x: modeSwitch.streaming ? 3 + modeSwitch.halfWidth : 3
            Behavior on x {
                enabled: !win.reducedMotion
                NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
            }
        }
        Row {
            anchors.fill: parent
            anchors.margins: 3
            spacing: 0
            Item {
                width: modeSwitch.halfWidth
                height: 31
                Row {
                    anchors.centerIn: parent
                    spacing: 6
                    FinnIcon {
                        name: "file-text"
                        size: 15
                        tint: modeSwitch.streaming ? FinnTheme.dim : FinnTheme.ink
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        text: win.tr("Teilen", "Share")
                        color: modeSwitch.streaming ? FinnTheme.dim : FinnTheme.ink
                        font.family: win.textFont
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Ctrl.mode = "share"
                }
            }
            Item {
                width: modeSwitch.halfWidth
                height: 31
                Row {
                    anchors.centerIn: parent
                    spacing: 6
                    FinnIcon {
                        name: "tv"
                        size: 15
                        tint: modeSwitch.streaming ? FinnTheme.ink : FinnTheme.dim
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        text: "AirPlay"
                        color: modeSwitch.streaming ? FinnTheme.ink : FinnTheme.dim
                        font.family: win.textFont
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Ctrl.mode = "airplay"
                }
            }
        }
        Rectangle {
            visible: modeSwitch.activeFocus
            anchors.fill: parent
            anchors.margins: -3
            radius: height / 2 + 3
            color: "transparent"
            border.color: FinnTheme.accent
            border.width: 2
        }
        Behavior on opacity { NumberAnimation { duration: 140 } }
    }

    component DeviceButton: Item {
        id: deviceButton
        property var device: null
        property bool selected: false
        property bool paired: false
        property int revealIndex: 0
        property bool compact: false
        readonly property bool tiny: win.compactWidth && win.tinyHeight
        readonly property bool narrow: win.compactWidth || win.compactHeight
        readonly property int iconDiameter: compact ? (win.compactWidth ? 42 : 44)
            : (tiny ? 38 : (narrow ? 44 : 52))
        readonly property int glyphSize: compact ? 17 : (tiny ? 17 : (narrow ? 19 : 23))
        readonly property int nameSize: compact ? (win.compactWidth ? 12 : 13) : (tiny ? 11 : (narrow ? 12 : 13))
        readonly property int kindSize: compact ? (win.compactWidth ? 11 : 12) : (tiny ? 10 : (narrow ? 11 : 12))
        readonly property int labelGap: compact ? (win.compactWidth ? 5 : 7) : (tiny ? 3 : (narrow ? 5 : 7))
        signal toggled()
        width: tiny ? 98 : 116
        height: compact ? 98 : (tiny ? 78 : (narrow ? 92 : 104))
        property bool revealed: win.reducedMotion
        Timer {
            interval: Math.max(0, deviceButton.revealIndex) * 52
            running: !win.reducedMotion && !deviceButton.revealed
            onTriggered: deviceButton.revealed = true
        }
        Item {
            id: deviceBody
            anchors.fill: parent
            scale: deviceButton.revealed ? 1 : 0.78
            opacity: deviceButton.revealed ? 1 : 0
            y: deviceButton.revealed ? 0 : 9
            Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
            Behavior on y {
                enabled: !win.reducedMotion
                NumberAnimation { duration: 360; easing.type: Easing.OutBack; easing.overshoot: 1.05 }
            }
            Behavior on scale {
                enabled: !win.reducedMotion
                NumberAnimation { duration: 380; easing.type: Easing.OutBack; easing.overshoot: 1.15 }
            }
            Column {
                anchors.top: parent.top
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: deviceButton.labelGap
                Item {
                    width: deviceButton.iconDiameter
                    height: width
                    anchors.horizontalCenter: parent.horizontalCenter
                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: deviceButton.selected ? -5 : 0
                        radius: width / 2
                        color: deviceButton.selected
                            ? FinnTheme.withAlpha(FinnTheme.accent, FinnTheme.dark ? 0.18 : 0.10)
                            : "transparent"
                        opacity: deviceButton.selected ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: 180 } }
                    }
                    Rectangle {
                        id: deviceIconBg
                        anchors.fill: parent
                        radius: width / 2
                        color: deviceButton.selected ? FinnTheme.accent : FinnTheme.tile
                        border.color: deviceButton.selected ? FinnTheme.accent : FinnTheme.hair
                        border.width: 1
                        scale: mouse.hovered ? 1.05 : (mouse.pressed ? 0.95 : 1.0)
                        Behavior on color { ColorAnimation { duration: 170; easing.type: Easing.OutCubic } }
                        Behavior on border.color { ColorAnimation { duration: 170 } }
                        Behavior on scale {
                            enabled: !win.reducedMotion
                            NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                        }
                        FinnIcon {
                            anchors.centerIn: parent
                            name: win.deviceIcon(deviceButton.device)
                            size: deviceButton.glyphSize
                            tint: deviceButton.selected ? FinnTheme.fill : FinnTheme.ink
                        }
                    }
                    Rectangle {
                        width: 20
                        height: 20
                        radius: 10
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.rightMargin: -2
                        anchors.bottomMargin: -2
                        color: FinnTheme.accent
                        border.color: FinnTheme.tile
                        border.width: 2
                        scale: deviceButton.selected ? 1 : 0
                        opacity: deviceButton.selected ? 1 : 0
                        Behavior on scale {
                            enabled: !win.reducedMotion
                            NumberAnimation { duration: 230; easing.type: Easing.OutBack; easing.overshoot: 1.4 }
                        }
                        Behavior on opacity { NumberAnimation { duration: 150 } }
                        FinnIcon {
                            anchors.centerIn: parent
                            name: "check"
                            size: 12
                            tint: "#FFFFFF"
                        }
                    }
                }
                Item {
                    width: deviceButton.width
                    height: labels.implicitHeight
                    anchors.horizontalCenter: parent.horizontalCenter
                    Rectangle {
                        anchors.centerIn: labels
                        width: Math.min(deviceButton.width, labels.width + 8)
                        height: labels.height + 4
                        radius: 4
                        color: FinnTheme.tile
                        opacity: 0.92
                    }
                    Column {
                        id: labels
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 1
                        Text {
                            width: Math.min(implicitWidth, deviceButton.width - 8)
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: deviceButton.device ? (deviceButton.device.name || "") : ""
                            color: FinnTheme.ink
                            font.family: win.textFont
                            font.pixelSize: deviceButton.nameSize
                            font.weight: Font.DemiBold
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: deviceButton.paired
                                ? win.tr("Gekoppelt", "Paired")
                                : win.deviceKind(deviceButton.device)
                            color: FinnTheme.mute
                            font.family: win.textFont
                            font.pixelSize: deviceButton.kindSize
                        }
                    }
                }
            }
            MouseArea {
                id: mouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: deviceButton.toggled()
            }
        }
    }

    Item {
        id: contentRoot
        anchors.fill: parent

        TextEdit {
            id: clipboardHelper
            x: -20
            y: -20
            width: 1
            height: 1
            opacity: 0
        }

        Item {
            id: mainContent
            anchors.fill: parent
            layer.enabled: win.anyPopupVisible
            layer.effect: MultiEffect {
                autoPaddingEnabled: false
                blurEnabled: true
                blur: 1.0
                blurMax: 16
                blurMultiplier: 1.0
                saturation: 1.0
                brightness: 1.0
                contrast: 1.0
            }

            Item {
                id: topBar
                width: parent.width
                height: (win.compactWidth && win.tinyHeight) ? 46 : (win.compactHeight ? 48 : 52)

                Item {
                    id: headerBand
                    width: parent.width
                    height: 44
                    anchors.top: parent.top

                    MouseArea {
                        anchors.fill: parent
                        onPressed: win.startSystemMove()
                        onDoubleClicked: {
                            if (win.visibility === Window.Maximized) win.showNormal()
                            else win.showMaximized()
                        }
                    }

                    Row {
                        anchors.left: parent.left
                        anchors.leftMargin: win.compactWidth ? 16 : 23
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 7
                        HandIcon {
                            size: 27
                            tint: FinnTheme.ink
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            visible: win.width >= 660
                            text: "Handshake"
                            color: FinnTheme.ink
                            font.family: win.displayFont
                            font.pixelSize: 18
                            font.weight: Font.DemiBold
                            font.letterSpacing: -0.8
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    ModeSwitch {
                        anchors.centerIn: parent
                        width: win.compactWidth ? 156 : 210
                    }

                    FinnIconButton {
                        anchors.right: parent.right
                        anchors.rightMargin: win.compactWidth ? 106 : 112
                        anchors.verticalCenter: parent.verticalCenter
                        iconName: "settings-03"
                        buttonSize: 31
                        iconSize: 16
                        radius: 15.5
                        tooltipText: win.tr("Einstellungen öffnen", "Open settings")
                        onClicked: Ctrl.openSettings()
                    }
                }
            }

            Item {
                id: pageArea
                anchors.top: topBar.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                transform: Translate { y: win.pageShift }

                Item {
                    id: shareView
                    anchors.fill: parent
                    visible: Ctrl.mode !== "airplay"

                    Item {
                        anchors.fill: parent
                        visible: (Ctrl.selectedFiles || []).length === 0 && win.sharePhase === "compose"

                        Column {
                            anchors.centerIn: parent
                            width: Math.min(430, parent.width - 40)
                            spacing: 8

                            HandshakeGesture {
                                width: 244
                                height: 188
                                anchors.horizontalCenter: parent.horizontalCenter
                                pose: "wave"
                                loop: true
                                ink: FinnTheme.ink
                                motionEnabled: !win.reducedMotion
                            }
                            Text {
                                width: parent.width
                                topPadding: 12
                                horizontalAlignment: Text.AlignHCenter
                                text: win.tr("Was möchtest du teilen?", "What do you want to share?")
                                color: FinnTheme.ink
                                font.family: win.displayFont
                                font.pixelSize: 25
                                font.weight: Font.DemiBold
                                font.letterSpacing: -0.8
                                wrapMode: Text.Wrap
                            }
                            Text {
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                text: win.tr("Ziehe Dateien hierher oder wähle sie aus.", "Drop files here or pick them.")
                                color: FinnTheme.dim
                                font.family: win.textFont
                                font.pixelSize: 14
                                wrapMode: Text.Wrap
                            }
                            Item { width: 1; height: 8 }
                            Row {
                                anchors.horizontalCenter: parent.horizontalCenter
                                spacing: 9
                                FinnButton {
                                    text: win.tr("Dateien auswählen", "Choose files")
                                    iconName: "files"
                                    variant: "primary"
                                    height: 42
                                    implicitHeight: 42
                                    radius: 21
                                    onClicked: win.openPicker(false)
                                }
                                FinnButton {
                                    text: win.tr("Ordner auswählen", "Choose folder")
                                    iconName: "folder"
                                    variant: "secondary"
                                    height: 42
                                    implicitHeight: 42
                                    radius: 21
                                    onClicked: win.openPicker(true)
                                }
                            }
                            Item { width: 1; height: 10 }
                            TextLink {
                                anchors.horizontalCenter: parent.horizontalCenter
                                label: win.tr("Gerät mit Code koppeln", "Pair device with code")
                                compact: true
                                onClicked: win.openPairingShow()
                            }
                        }
                    }

                    Item {
                        anchors.fill: parent
                        visible: (Ctrl.selectedFiles || []).length > 0 && win.sharePhase === "compose"

                        SheetScroll {
                            id: pickerFlick
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: pickerBottom.top
                            contentHeight: Math.max(height, pickerInner.implicitHeight + (win.compactWidth ? 0 : 12))

                            Column {
                                id: pickerInner
                                width: pickerFlick.width - 2 * win.pickerSide
                                x: win.pickerSide
                                y: win.pickerTop
                                spacing: win.pickerSpacing

                                Item {
                                    id: fileStrip
                                    readonly property int expandedHeight: Math.min(win.compactHeight ? 168 : 212, Math.max(0, (Ctrl.selectedFiles || []).length) * 42 + 46)
                                    width: parent.width
                                    height: win.fileHeadHeight + (win.filesExpanded ? expandedHeight + 1 : 0)
                                    clip: true
                                    Behavior on height {
                                        enabled: !win.reducedMotion
                                        NumberAnimation { duration: 230; easing.type: Easing.OutCubic }
                                    }
                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 16
                                        color: FinnTheme.surfaceInput
                                    }
                                    Item {
                                        width: parent.width
                                        height: win.fileHeadHeight
                                        anchors.top: parent.top
                                        Row {
                                            anchors.fill: parent
                                            anchors.leftMargin: win.compactWidth ? 10 : 16
                                            anchors.rightMargin: win.compactWidth ? 6 : 8
                                            spacing: 8
                                            Item {
                                                width: Math.max(0, parent.width - stripButtons.width - 8)
                                                height: win.fileHeadHeight
                                                MouseArea {
                                                    anchors.fill: parent
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: win.filesExpanded = !win.filesExpanded
                                                }
                                                Row {
                                                    anchors.fill: parent
                                                    spacing: win.compactWidth ? 6 : 12
                                                    Item {
                                                        visible: !win.compactWidth
                                                        width: visible ? 42 : 0
                                                        height: 39
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        Repeater {
                                                            model: Math.min(3, (Ctrl.selectedFiles || []).length)
                                                            delegate: Rectangle {
                                                                width: 27
                                                                height: 34
                                                                radius: 6
                                                                x: 7 + index * 4
                                                                y: 3 - index * 2
                                                                z: 3 - index
                                                                rotation: index === 0 ? 0 : (index === 1 ? 8 : -9)
                                                                color: FinnTheme.tile
                                                                border.color: FinnTheme.hair
                                                                border.width: 1
                                                                FinnIcon {
                                                                    anchors.centerIn: parent
                                                                    name: "file-text"
                                                                    size: 14
                                                                    tint: FinnTheme.dim
                                                                }
                                                            }
                                                        }
                                                    }
                                                    Column {
                                                        width: Math.max(0, parent.width - (win.compactWidth ? 0 : 54) - fileChevron.width - 6)
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        spacing: 2
                                                        Text {
                                                            width: parent.width
                                                            text: win.fileCountLabel((Ctrl.selectedFiles || []).length) + " · " + win.formatBytes(Ctrl.selectedBytes)
                                                            color: FinnTheme.ink
                                                            font.family: win.textFont
                                                            font.pixelSize: win.compactWidth ? 13 : 14
                                                            font.weight: Font.DemiBold
                                                            elide: Text.ElideRight
                                                        }
                                                        Text {
                                                            width: parent.width
                                                            text: (Ctrl.selectedFiles || []).map(f => String(f.name || f.path || "")).join(", ")
                                                            color: FinnTheme.mute
                                                            font.family: win.textFont
                                                            font.pixelSize: win.compactWidth ? 11 : 12
                                                            elide: Text.ElideRight
                                                        }
                                                    }
                                                    FinnIcon {
                                                        id: fileChevron
                                                        name: "chevron-right"
                                                        size: win.compactWidth ? 14 : 16
                                                        tint: FinnTheme.dim
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        rotation: win.filesExpanded ? 270 : 90
                                                        Behavior on rotation {
                                                            enabled: !win.reducedMotion
                                                            NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                                                        }
                                                    }
                                                }
                                            }
                                            Row {
                                                id: stripButtons
                                                anchors.verticalCenter: parent.verticalCenter
                                                spacing: 2
                                                FinnButton {
                                                    text: win.width >= 520 ? win.tr("Hinzufügen", "Add") : ""
                                                    iconName: "plus"
                                                    variant: "secondary"
                                                    height: win.compactWidth ? 30 : 32
                                                    implicitHeight: win.compactWidth ? 30 : 32
                                                    radius: height / 2
                                                    onClicked: win.openPicker(false)
                                                }
                                            }
                                        }
                                    }
                                    Rectangle {
                                        y: win.fileHeadHeight
                                        x: win.compactWidth ? 10 : 16
                                        width: parent.width - 2 * x
                                        height: 1
                                        color: FinnTheme.hair
                                        opacity: win.filesExpanded ? 1 : 0
                                        Behavior on opacity { NumberAnimation { duration: 160 } }
                                    }
                                    SheetScroll {
                                        y: win.fileHeadHeight + 1
                                        width: parent.width
                                        height: Math.max(0, parent.height - win.fileHeadHeight - 1)
                                        visible: win.filesExpanded
                                        contentHeight: fileListCol.implicitHeight + 8
                                        Column {
                                            id: fileListCol
                                            width: parent.width
                                            y: 4
                                            Repeater {
                                                model: Ctrl.selectedFiles || []
                                                delegate: Item {
                                                    width: fileListCol.width
                                                    height: 42
                                                    Rectangle {
                                                        anchors.fill: parent
                                                        anchors.leftMargin: 8
                                                        anchors.rightMargin: 8
                                                        radius: 8
                                                        color: rowHover.hovered ? FinnTheme.tile : "transparent"
                                                    }
                                                    Row {
                                                        anchors.fill: parent
                                                        anchors.leftMargin: 18
                                                        anchors.rightMargin: 8
                                                        spacing: 10
                                                        FinnIcon {
                                                            name: modelData.isDir ? "folder" : "file-text"
                                                            size: 16
                                                            tint: FinnTheme.dim
                                                            anchors.verticalCenter: parent.verticalCenter
                                                        }
                                                        Text {
                                                            width: Math.max(0, parent.width - 16 - 10 - fileSize.width - 10 - 30 - 16)
                                                            anchors.verticalCenter: parent.verticalCenter
                                                            text: String(modelData.name || modelData.path || "")
                                                            color: FinnTheme.ink
                                                            font.family: win.textFont
                                                            font.pixelSize: 12
                                                            elide: Text.ElideMiddle
                                                        }
                                                        Text {
                                                            id: fileSize
                                                            anchors.verticalCenter: parent.verticalCenter
                                                            text: win.formatBytes(modelData.size)
                                                            color: FinnTheme.mute
                                                            font.family: win.textFont
                                                            font.pixelSize: 12
                                                        }
                                                        FinnIconButton {
                                                            iconName: "x"
                                                            buttonSize: 28
                                                            iconSize: 13
                                                            radius: 14
                                                            tooltipText: win.tr("Datei entfernen", "Remove file")
                                                            anchors.verticalCenter: parent.verticalCenter
                                                            onClicked: {
                                                                if ((Ctrl.selectedFiles || []).length <= 1) {
                                                                    win.filesExpanded = false
                                                                    Ctrl.clearFiles()
                                                                } else {
                                                                    Ctrl.removeFile(index)
                                                                }
                                                            }
                                                        }
                                                    }
                                                    MouseArea {
                                                        id: rowHover
                                                        anchors.fill: parent
                                                        hoverEnabled: true
                                                        acceptedButtons: Qt.NoButton
                                                    }
                                                }
                                            }
                                            Item {
                                                width: fileListCol.width
                                                height: 38
                                                FinnIconButton {
                                                    anchors.centerIn: parent
                                                    iconName: "trash"
                                                    buttonSize: 28
                                                    iconSize: 13
                                                    radius: 14
                                                    opacity: 0.75
                                                    tooltipText: win.tr("Auswahl leeren", "Clear selection")
                                                    onClicked: {
                                                        win.filesExpanded = false
                                                        Ctrl.clearFiles()
                                                        win.selectedDeviceKeys = []
                                                    }
                                                }
                                                Text {
                                                    anchors.left: parent.left
                                                    anchors.leftMargin: 18
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: win.tr("Auswahl leeren", "Clear selection")
                                                    color: FinnTheme.dim
                                                    font.family: win.textFont
                                                    font.pixelSize: 12
                                                }
                                            }
                                        }
                                    }
                                }

                                Item {
                                    id: devicesHeader
                                    width: parent.width
                                    height: 32
                                    Text {
                                        anchors.left: parent.left
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: win.tr("In der Nähe", "Nearby")
                                        color: FinnTheme.ink
                                        font.family: win.displayFont
                                        font.pixelSize: win.compactWidth ? 15 : 16
                                        font.weight: Font.DemiBold
                                    }
                                    Row {
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 2
                                        Rectangle {
                                            id: searchBox
                                            visible: win.searchOpen
                                            width: Math.min(190, Math.max(120, devicesHeader.width - 200))
                                            height: 32
                                            radius: 16
                                            color: FinnTheme.surfaceInput
                                            border.color: FinnTheme.hair
                                            border.width: 1
                                            onVisibleChanged: if (visible) Qt.callLater(function() { deviceSearchInput.forceActiveFocus() })
                                            Row {
                                                anchors.fill: parent
                                                anchors.leftMargin: 10
                                                anchors.rightMargin: 4
                                                spacing: 6
                                                FinnIcon {
                                                    name: "search-01"
                                                    size: 15
                                                    tint: FinnTheme.dim
                                                    anchors.verticalCenter: parent.verticalCenter
                                                }
                                                TextInput {
                                                    id: deviceSearchInput
                                                    width: Math.max(0, parent.width - 15 - 6 - 24 - 12)
                                                    height: parent.height
                                                    verticalAlignment: TextInput.AlignVCenter
                                                    color: FinnTheme.ink
                                                    font.family: win.textFont
                                                    font.pixelSize: 13
                                                    selectByMouse: false
                                                    clip: true
                                                    text: win.deviceFilter
                                                    onTextChanged: win.deviceFilter = text
                                                    Keys.onEscapePressed: {
                                                        win.deviceFilter = ""
                                                        win.searchOpen = false
                                                    }
                                                    Text {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        visible: parent.text.length === 0
                                                        text: win.tr("Gerät suchen", "Search devices")
                                                        color: FinnTheme.mute
                                                        font.family: win.textFont
                                                        font.pixelSize: 13
                                                    }
                                                }
                                                FinnIconButton {
                                                    iconName: "x"
                                                    buttonSize: 24
                                                    iconSize: 12
                                                    radius: 12
                                                    tooltipText: win.tr("Suche schließen", "Close search")
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    onClicked: {
                                                        win.deviceFilter = ""
                                                        win.searchOpen = false
                                                    }
                                                }
                                            }
                                        }
                                        FinnIconButton {
                                            visible: !win.searchOpen
                                            iconName: "search-01"
                                            buttonSize: 32
                                            iconSize: 16
                                            radius: 16
                                            tooltipText: win.tr("Gerät suchen", "Search devices")
                                            onClicked: win.searchOpen = true
                                        }
                                        Item {
                                            width: 32
                                            height: 32
                                            FinnIconButton {
                                                id: radarToggle
                                                anchors.fill: parent
                                                iconName: win.manyMode ? "" : "grid"
                                                buttonSize: 32
                                                iconSize: 16
                                                radius: 16
                                                tooltipText: win.manyMode ? win.tr("Radar anzeigen", "Show radar") : win.tr("Alle Geräte anzeigen", "Show all devices")
                                                onClicked: win.manyMode = !win.manyMode
                                            }
                                            RadarGlyph {
                                                visible: win.manyMode
                                                enabled: false
                                                anchors.centerIn: parent
                                                tint: FinnTheme.ink
                                            }
                                        }
                                        FinnIconButton {
                                            iconName: "refresh"
                                            buttonSize: 32
                                            iconSize: 16
                                            radius: 16
                                            rotation: win.discovering ? 360 : 0
                                            Behavior on rotation {
                                                enabled: !win.reducedMotion
                                                NumberAnimation { duration: 650; easing.type: Easing.OutCubic }
                                            }
                                            tooltipText: win.tr("Erneut suchen", "Search again")
                                            onClicked: win.refreshDiscovery()
                                        }
                                    }
                                }

                                Item {
                                    id: devicesBody
                                    width: parent.width
                                    height: win.discovering ? 270 : (win.filteredDevices().length === 0 ? 270 : (win.manyMode ? matrix.height + 36 : orbit.height))

                                    Item {
                                        anchors.fill: parent
                                        visible: win.discovering
                                        Column {
                                            anchors.centerIn: parent
                                            spacing: 10
                                            HandshakeGesture {
                                                width: 160
                                                height: 123
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                pose: "discover"
                                                loop: true
                                                ink: FinnTheme.ink
                                                motionEnabled: !win.reducedMotion
                                            }
                                            Text {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                text: win.tr("Suche nach Geräten …", "Looking for devices …")
                                                color: FinnTheme.dim
                                                font.family: win.textFont
                                                font.pixelSize: 14
                                            }
                                        }
                                    }

                                    Item {
                                        anchors.fill: parent
                                        visible: !win.discovering && win.filteredDevices().length === 0
                                        Column {
                                            anchors.centerIn: parent
                                            width: Math.min(380, parent.width - 24)
                                            spacing: 12
                                            HandshakeGesture {
                                                width: 132
                                                height: 101
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                pose: "discover"
                                                loop: false
                                                ink: FinnTheme.ink
                                                motionEnabled: !win.reducedMotion
                                            }
                                            Text {
                                                width: parent.width
                                                horizontalAlignment: Text.AlignHCenter
                                                text: win.tr("Keine Geräte gefunden.", "No devices found.")
                                                color: FinnTheme.dim
                                                font.family: win.textFont
                                                font.pixelSize: 14
                                            }
                                            FinnButton {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                text: win.deviceFilter.length > 0
                                                    ? win.tr("Suche leeren", "Clear search")
                                                    : win.tr("Einstellungen prüfen", "Check settings")
                                                variant: "secondary"
                                                height: 34
                                                implicitHeight: 34
                                                radius: 17
                                                onClicked: {
                                                    if (win.deviceFilter.length > 0) win.deviceFilter = ""
                                                    else Ctrl.openSettings()
                                                }
                                            }
                                        }
                                    }

                                    Item {
                                        anchors.fill: parent
                                        visible: !win.discovering && win.filteredDevices().length > 0 && win.manyMode
                                        Grid {
                                            id: matrix
                                            y: win.compactHeight ? 8 : 18
                                            width: parent.width
                                            columns: win.width < 560 ? 3 : 4
                                            horizontalItemAlignment: Grid.AlignHCenter
                                            verticalItemAlignment: Grid.AlignVCenter
                                            columnSpacing: 4
                                            rowSpacing: 4
                                            Repeater {
                                                model: win.filteredDevices()
                                                delegate: DeviceButton {
                                                    width: Math.floor((matrix.width - (matrix.columns - 1) * 4) / matrix.columns)
                                                    height: 98
                                                    compact: true
                                                    device: modelData
                                                    selected: win.isDeviceSelected(modelData.key)
                                                    paired: win.devicePaired(modelData)
                                                    revealIndex: index
                                                    onToggled: win.toggleDevice(modelData.key)
                                                }
                                            }
                                        }
                                    }

                                    Item {
                                        id: orbit
                                        visible: !win.discovering && win.filteredDevices().length > 0 && !win.manyMode
                                        width: parent.width
                                        height: Math.max((win.compactWidth && win.tinyHeight) ? 232 : 300,
                                            Math.min(380, pickerFlick.height - (win.pickerTop + win.fileHeadHeight + win.pickerSpacing + devicesHeader.height + win.pickerSpacing + (win.compactWidth ? 0 : 10))))
                                        property real rippleProgress: 0
                                        NumberAnimation {
                                            target: orbit
                                            property: "rippleProgress"
                                            from: 0
                                            to: 1
                                            duration: 4800
                                            loops: Animation.Infinite
                                            running: !win.reducedMotion && orbit.visible
                                        }
                                        Item {
                                            id: rings
                                            x: orbit.width * 0.12
                                            y: orbit.height * 0.11
                                            width: orbit.width * 0.76
                                            height: orbit.height * 0.68
                                            EllipseRing {
                                                anchors.fill: parent
                                                strokeOpacity: 0.76
                                            }
                                            EllipseRing {
                                                x: rings.width * 0.14
                                                y: rings.height * 0.14
                                                width: rings.width * 0.72
                                                height: rings.height * 0.72
                                                strokeOpacity: 0.7
                                            }
                                            EllipseRing {
                                                x: rings.width * 0.28
                                                y: rings.height * 0.28
                                                width: rings.width * 0.44
                                                height: rings.height * 0.44
                                                strokeOpacity: 0.65
                                            }
                                        }
                                        EllipseRing {
                                            visible: !win.reducedMotion
                                            x: rings.x
                                            y: rings.y
                                            width: rings.width
                                            height: rings.height
                                            strokeColor: FinnTheme.accent
                                            strokeOpacity: 0.4
                                            transformOrigin: Item.Center
                                            opacity: orbit.rippleProgress < 0.87 ? 0.9 * (1 - orbit.rippleProgress / 0.87) : 0
                                            scale: 0.22 + 0.96 * orbit.rippleProgress
                                        }
                                        Item {
                                            id: localDevice
                                            readonly property bool localTiny: win.compactWidth && win.tinyHeight
                                            readonly property bool localNarrow: win.compactWidth || win.compactHeight
                                            readonly property int localIcon: localTiny ? 38 : (localNarrow ? 44 : 52)
                                            x: orbit.width / 2 - width / 2
                                            y: orbit.height * 0.45 - win.orbitPeerOffset
                                            width: localTiny ? 106 : (win.compactWidth ? 132 : 145)
                                            height: 100
                                            Column {
                                                anchors.top: parent.top
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                spacing: localDevice.localTiny ? 5 : 7
                                                Item {
                                                    width: localDevice.localIcon
                                                    height: width
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    Rectangle {
                                                        anchors.centerIn: parent
                                                        width: parent.width + (localDevice.localTiny ? 11 : 14)
                                                        height: width
                                                        radius: width / 2
                                                        color: FinnTheme.tile
                                                    }
                                                    Rectangle {
                                                        anchors.fill: parent
                                                        radius: width / 2
                                                        color: FinnTheme.surfaceInput
                                                        HandIcon {
                                                            anchors.centerIn: parent
                                                            size: localDevice.localTiny ? 22 : (localDevice.localIcon === 44 ? 26 : 31)
                                                            tint: FinnTheme.ink
                                                        }
                                                    }
                                                }
                                                Item {
                                                    width: parent.width
                                                    height: localLabels.implicitHeight
                                                    Rectangle {
                                                        anchors.centerIn: localLabels
                                                        width: localLabels.width + 8
                                                        height: localLabels.height + 4
                                                        radius: 4
                                                        color: FinnTheme.tile
                                                        opacity: 0.92
                                                    }
                                                    Column {
                                                        id: localLabels
                                                        anchors.horizontalCenter: parent.horizontalCenter
                                                        spacing: 1
                                                        Text {
                                                            width: Math.min(implicitWidth, localDevice.localTiny ? 100 : 132)
                                                            anchors.horizontalCenter: parent.horizontalCenter
                                                            text: Ctrl.aliasName.length > 0 ? Ctrl.aliasName : "Handshake"
                                                            color: FinnTheme.ink
                                                            font.family: win.textFont
                                                            font.pixelSize: localDevice.localTiny ? 11 : (win.compactWidth || win.compactHeight ? 12 : 13)
                                                            font.weight: Font.DemiBold
                                                            elide: Text.ElideRight
                                                        }
                                                        Text {
                                                            anchors.horizontalCenter: parent.horizontalCenter
                                                            text: win.tr("Dieses Gerät", "This device")
                                                            color: FinnTheme.mute
                                                            font.family: win.textFont
                                                            font.pixelSize: localDevice.localTiny ? 10 : 12
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                        Repeater {
                                            model: win.visibleOrbitDevices()
                                            delegate: DeviceButton {
                                                readonly property int orbitCount: Math.min(win.filteredDevices().length, 6)
                                                readonly property real angle: (((orbitCount === 2 ? 0 : -90) + index * 360 / Math.max(1, orbitCount) + (orbitCount === 6 ? -60 : 0)) * Math.PI) / 180
                                                x: orbit.width * 0.5 + orbit.width * 0.38 * Math.cos(angle) - width / 2
                                                y: orbit.height * 0.45 + orbit.height * 0.34 * Math.sin(angle) - win.orbitPeerOffset
                                                device: modelData
                                                selected: win.isDeviceSelected(modelData.key)
                                                paired: win.devicePaired(modelData)
                                                revealIndex: index
                                                onToggled: win.toggleDevice(modelData.key)
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        Item {
                            id: pickerBottom
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: (win.compactWidth ? 84 : 106) + (win.extraSelectedNames().length > 0 ? 22 : 0)
                            Column {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                anchors.leftMargin: win.pickerSide
                                anchors.rightMargin: win.pickerSide
                                anchors.bottomMargin: win.compactWidth ? 10 : 19
                                spacing: 0
                                Text {
                                    visible: win.extraSelectedNames().length > 0
                                    height: visible ? 22 : 0
                                    width: parent.width
                                    text: win.tr("Auswahl: ", "Selected: ") + win.extraSelectedNames().join(", ")
                                    color: FinnTheme.dim
                                    font.family: win.textFont
                                    font.pixelSize: 12
                                    elide: Text.ElideRight
                                }
                                Row {
                                    id: sendRow
                                    readonly property bool canSend: win.selectedDeviceKeys.length > 0 || String(Ctrl.selectedDeviceKey || "").length > 0
                                    readonly property string targetLabel: win.primaryTargetLabel() || win.tr("Gerät", "device")
                                    width: parent.width
                                    height: win.compactWidth ? 40 : 44
                                    spacing: 10
                                    FinnButton {
                                        width: Math.max(0, sendRow.width - qrButton.width - pairButton.width - 20)
                                        height: win.compactWidth ? 40 : 44
                                        implicitHeight: win.compactWidth ? 40 : 44
                                        radius: win.compactWidth ? 20 : 22
                                        variant: "primary"
                                        iconName: sendRow.canSend ? "forward" : ""
                                        text: sendRow.canSend
                                            ? win.tr("An " + sendRow.targetLabel + " senden", "Send to " + sendRow.targetLabel)
                                            : win.tr("Gerät auswählen", "Choose a device")
                                        enabled: sendRow.canSend && !win.discovering
                                        onClicked: win.sendSelected()
                                    }
                                    FinnButton {
                                        id: qrButton
                                        width: win.compactWidth ? 40 : 44
                                        height: win.compactWidth ? 40 : 44
                                        implicitHeight: win.compactWidth ? 40 : 44
                                        radius: win.compactWidth ? 20 : 22
                                        variant: "secondary"
                                        iconName: "grid"
                                        text: ""
                                        Accessible.role: Accessible.Button
                                        Accessible.name: win.tr("Quick Share QR-Code", "Quick Share QR code")
                                        onClicked: Ctrl.sendViaQuickShareQr()
                                    }
                                    FinnButton {
                                        id: pairButton
                                        text: win.tr("Koppeln", "Pair")
                                        variant: "secondary"
                                        height: win.compactWidth ? 40 : 44
                                        implicitHeight: win.compactWidth ? 40 : 44
                                        radius: win.compactWidth ? 20 : 22
                                        onClicked: win.openPairingShow()
                                    }
                                }
                                Item { width: 1; height: win.compactWidth ? 4 : 13 }
                                Item {
                                    width: parent.width
                                    height: 22
                                    Row {
                                        anchors.centerIn: parent
                                        spacing: win.compactWidth ? 10 : 24
                                        TextLink {
                                            label: win.tr("Im Browser teilen", "Share in browser")
                                            iconName: "globe"
                                            iconSize: 15
                                            trailingArrow: true
                                            compact: true
                                            onClicked: {
                                                win.browserStarting = true
                                                win.browserOpen = true
                                                Ctrl.shareViaBrowser()
                                            }
                                        }
                                        TextLink {
                                            label: win.tr("Code eingeben", "Enter code")
                                            iconName: "keyboard"
                                            iconSize: 15
                                            compact: true
                                            onClicked: win.openPairingEnter()
                                        }
                                        TextLink {
                                            label: win.tr("Weboberfläche", "Web interface")
                                            iconName: "internet"
                                            iconSize: 15
                                            compact: true
                                            onClicked: Ctrl.openWebUi()
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Item {
                        anchors.fill: parent
                        visible: win.sharePhase === "sending"
                        Column {
                            anchors.centerIn: parent
                            width: Math.min(420, parent.width - 40)
                            spacing: 0
                            HandshakeGesture {
                                width: 244
                                height: 188
                                anchors.horizontalCenter: parent.horizontalCenter
                                pose: {
                                    const job = win.activeJob()
                                    return (job && job.state === "waiting") ? "receive" : "send"
                                }
                                loop: true
                                ink: FinnTheme.ink
                                motionEnabled: !win.reducedMotion
                            }
                            Item { width: 1; height: 4 }
                            Text {
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                text: {
                                    const job = win.activeJob()
                                    const target = win.sendTargets.length > 0
                                        ? win.sendTargets
                                        : (job && job.to ? job.to : (Ctrl.selectedDeviceKey ? win.primaryTargetLabel() : win.tr("Gerät", "device")))
                                    if (job && job.state === "waiting")
                                        return win.tr("Warte auf " + target, "Waiting for " + target)
                                    return win.tr("Sende an " + target, "Sending to " + target)
                                }
                                color: FinnTheme.ink
                                font.family: win.displayFont
                                font.pixelSize: 23
                                font.weight: Font.DemiBold
                                font.letterSpacing: -0.8
                                wrapMode: Text.Wrap
                            }
                            Item { width: 1; height: 6 }
                            Text {
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                text: win.sendSummary.length > 0
                                    ? win.sendSummary
                                    : (win.fileCountLabel((Ctrl.selectedFiles || []).length) + " · " + win.formatBytes(Ctrl.selectedBytes))
                                color: FinnTheme.dim
                                font.family: win.textFont
                                font.pixelSize: 14
                            }
                            Item { width: 1; height: 20 }
                            Column {
                                width: parent.width
                                spacing: 8
                                Rectangle {
                                    id: sendTrack
                                    width: parent.width
                                    height: 7
                                    radius: 3.5
                                    color: FinnTheme.surfaceInput
                                    Rectangle {
                                        height: parent.height
                                        radius: 3.5
                                        color: FinnTheme.accent
                                        width: parent.width * win.jobProgress(win.activeJob())
                                        Behavior on width {
                                            enabled: !win.reducedMotion
                                            NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                                        }
                                    }
                                }
                                Row {
                                    width: parent.width
                                    Text {
                                        width: parent.width - 56
                                        text: win.activeJob() ? (win.activeJob().progressText || "") : ""
                                        color: FinnTheme.dim
                                        font.family: win.textFont
                                        font.pixelSize: 12
                                        elide: Text.ElideRight
                                    }
                                    Text {
                                        width: 56
                                        horizontalAlignment: Text.AlignRight
                                        text: Math.round(win.jobProgress(win.activeJob()) * 100) + " %"
                                        color: FinnTheme.ink
                                        font.family: win.textFont
                                        font.pixelSize: 12
                                        font.weight: Font.DemiBold
                                    }
                                }
                            }
                            Item { width: 1; height: 22 }
                            Row {
                                anchors.horizontalCenter: parent.horizontalCenter
                                spacing: 9
                                FinnButton {
                                    text: win.tr("Im Hintergrund", "Continue in background")
                                    iconName: "minus-sign"
                                    variant: "secondary"
                                    height: 42
                                    implicitHeight: 42
                                    radius: 21
                                    onClicked: {
                                        win.visible = false
                                        Ctrl.setBackgroundNotice(true)
                                    }
                                }
                                FinnButton {
                                    text: win.tr("Abbrechen", "Cancel")
                                    variant: "ghost"
                                    height: 42
                                    implicitHeight: 42
                                    radius: 21
                                    onClicked: {
                                        const job = win.activeJob()
                                        if (job) Ctrl.cancelJob(job.id)
                                        win.sendPending = false
                                        sendPendingTimer.stop()
                                        win.sharePhase = "compose"
                                    }
                                }
                            }
                        }
                    }

                    Item {
                        anchors.fill: parent
                        visible: win.sharePhase === "sent"
                        Column {
                            anchors.centerIn: parent
                            width: Math.min(420, parent.width - 40)
                            spacing: 0
                            HandshakeGesture {
                                width: 244
                                height: 188
                                anchors.horizontalCenter: parent.horizontalCenter
                                pose: "success"
                                ink: FinnTheme.ink
                                motionEnabled: !win.reducedMotion
                            }
                            Item { width: 1; height: 4 }
                            Text {
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                text: win.tr("An " + (win.sendTargets.length > 0 ? win.sendTargets : "Gerät") + " gesendet",
                                             "Sent to " + (win.sendTargets.length > 0 ? win.sendTargets : "device"))
                                color: FinnTheme.ink
                                font.family: win.displayFont
                                font.pixelSize: 23
                                font.weight: Font.DemiBold
                                font.letterSpacing: -0.8
                                wrapMode: Text.Wrap
                            }
                            Item { width: 1; height: 6 }
                            Text {
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                text: win.sendSummary
                                color: FinnTheme.dim
                                font.family: win.textFont
                                font.pixelSize: 14
                            }
                            Item { width: 1; height: 22 }
                            Row {
                                anchors.horizontalCenter: parent.horizontalCenter
                                spacing: 9
                                FinnButton {
                                    text: win.tr("Weiter teilen", "Share more")
                                    variant: "secondary"
                                    height: 42
                                    implicitHeight: 42
                                    radius: 21
                                    onClicked: {
                                        win.sharePhase = "compose"
                                        win.sendTargets = ""
                                        win.sendSummary = ""
                                    }
                                }
                                FinnButton {
                                    text: win.tr("Fertig", "Done")
                                    variant: "primary"
                                    height: 42
                                    implicitHeight: 42
                                    radius: 21
                                    onClicked: {
                                        win.sharePhase = "compose"
                                        win.sendPending = false
                                        sendPendingTimer.stop()
                                        win.sendTargets = ""
                                        win.sendSummary = ""
                                        Ctrl.clearFiles()
                                        win.selectedDeviceKeys = []
                                    }
                                }
                            }
                        }
                    }
                }

                Item {
                    id: airView
                    anchors.fill: parent
                    visible: Ctrl.mode === "airplay"

                    SheetScroll {
                        id: airFlick
                        anchors.fill: parent
                        contentHeight: Math.max(height, airCol.implicitHeight + 64)

                        Column {
                            id: airCol
                            width: Math.min(670, airFlick.width - 60)
                            x: (airFlick.width - width) / 2
                            y: 12
                            spacing: 0

                            Item {
                                width: parent.width
                                height: 44
                                Text {
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "AirPlay"
                                    color: FinnTheme.ink
                                    font.family: win.displayFont
                                    font.pixelSize: 25
                                    font.weight: Font.DemiBold
                                    font.letterSpacing: -0.8
                                }
                                TextLink {
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    label: win.tr("Erneut suchen", "Search again")
                                    iconName: "refresh"
                                    iconSize: 14
                                    compact: true
                                    onClicked: if (!Ctrl.airPlayBusy) Ctrl.refreshAirPlay()
                                }
                            }

                            Text {
                                visible: (Ctrl.airPlayError || "").length > 0
                                width: parent.width
                                topPadding: 8
                                bottomPadding: 4
                                text: Ctrl.airPlayError || ""
                                color: FinnTheme.danger
                                font.family: win.textFont
                                font.pixelSize: 12
                                wrapMode: Text.Wrap
                            }

                            Item {
                                width: parent.width
                                height: 50
                                Text {
                                    anchors.left: parent.left
                                    anchors.bottom: parent.bottom
                                    anchors.bottomMargin: 7
                                    text: win.tr("An ein Gerät senden", "Send to a device")
                                    color: FinnTheme.ink
                                    font.family: win.textFont
                                    font.pixelSize: 15
                                    font.weight: Font.DemiBold
                                    font.letterSpacing: -0.4
                                }
                            }

                            Column {
                                width: parent.width
                                spacing: 0
                                Repeater {
                                    model: Ctrl.airPlayReceivers
                                    delegate: MediaRow {
                                        iconName: modelData.screen === false ? "volume-max" : "tv"
                                        title: modelData.name || "AirPlay"
                                        subtitle: modelData.screen === true
                                            ? win.tr("Bildschirm und Audio", "Screen and audio")
                                            : (modelData.screen === false ? win.tr("Nur Audio", "Audio only") : win.tr("Empfänger", "Receiver"))
                                        actionText: win.tr("Spiegeln", "Mirror")
                                        actionEnabled: Ctrl.airPlayMirrorAvailable && !Ctrl.airPlayBusy && (modelData.ip || "").length > 0
                                        showDivider: index > 0
                                        onActionClicked: Ctrl.airPlayMirrorConnect(modelData.ip, 0, "")
                                    }
                                }
                                Repeater {
                                    model: Ctrl.airPlayMirrorDevices
                                    delegate: MediaRow {
                                        iconName: "tv"
                                        title: modelData.name || "AirPlay"
                                        subtitle: modelData.ip || ""
                                        actionText: win.tr("Spiegeln", "Mirror")
                                        actionEnabled: Ctrl.airPlayMirrorAvailable && !Ctrl.airPlayBusy
                                        showDivider: index > 0 || Ctrl.airPlayReceivers.length > 0
                                        onActionClicked: Ctrl.airPlayMirrorConnect(modelData.ip, modelData.port || 0, "")
                                    }
                                }
                                Repeater {
                                    model: Ctrl.airPlaySpeakers
                                    delegate: MediaRow {
                                        iconName: "volume-02"
                                        title: modelData.name || "AirPlay"
                                        subtitle: win.tr("Lautsprecher", "Speaker")
                                        actionText: win.tr("Abspielen", "Play")
                                        actionEnabled: !Ctrl.airPlayBusy
                                        showDivider: index > 0 || Ctrl.airPlayReceivers.length > 0 || Ctrl.airPlayMirrorDevices.length > 0
                                        onActionClicked: Ctrl.airPlaySpeakersPlay(modelData.id)
                                    }
                                }
                            }

                            Item {
                                visible: Ctrl.airPlayReceivers.length === 0 && Ctrl.airPlayMirrorDevices.length === 0 && Ctrl.airPlaySpeakers.length === 0
                                width: parent.width
                                height: 164
                                Text {
                                    anchors.centerIn: parent
                                    width: Math.min(360, parent.width - 24)
                                    horizontalAlignment: Text.AlignHCenter
                                    text: win.tr("Keine Empfänger gefunden. Apple TV oder AirPlay-Lautsprecher müssen im selben Netzwerk sichtbar sein.",
                                               "No receivers found. Apple TV or AirPlay speakers must be visible on the same network.")
                                    color: FinnTheme.dim
                                    font.family: win.textFont
                                    font.pixelSize: 13
                                    wrapMode: Text.Wrap
                                }
                            }

                            Item {
                                width: parent.width
                                height: 50
                                Text {
                                    anchors.left: parent.left
                                    anchors.bottom: parent.bottom
                                    anchors.bottomMargin: 7
                                    text: win.tr("Auf diesem Gerät empfangen", "Receive on this device")
                                    color: FinnTheme.ink
                                    font.family: win.textFont
                                    font.pixelSize: 15
                                    font.weight: Font.DemiBold
                                    font.letterSpacing: -0.4
                                }
                            }

                            Column {
                                width: parent.width
                                spacing: 0
                                MediaRow {
                                    iconName: "tv"
                                    title: win.tr("Bildschirm und Audio", "Screen and audio")
                                    subtitle: Ctrl.airPlayReceiverActive === "mirror"
                                        ? win.tr("Empfang aktiv", "Reception active")
                                        : (Ctrl.airPlayReceiverMirrorAvailable
                                            ? win.tr("Über UxPlay empfangen", "Receive via UxPlay")
                                            : win.tr("UxPlay ist nicht installiert", "UxPlay is not installed"))
                                    actionText: Ctrl.airPlayReceiverActive === "mirror"
                                        ? win.tr("Beenden", "Stop")
                                        : win.tr("Starten", "Start")
                                    actionPrimary: Ctrl.airPlayReceiverActive === "mirror"
                                    actionEnabled: Ctrl.airPlayReceiverActive === "mirror" || (Ctrl.airPlayReceiverMirrorAvailable && !Ctrl.airPlayBusy)
                                    onActionClicked: {
                                        if (Ctrl.airPlayReceiverActive === "mirror") Ctrl.airPlayReceiverStop()
                                        else Ctrl.airPlayReceiverStart("mirror")
                                    }
                                }
                                MediaRow {
                                    iconName: "play"
                                    title: win.tr("Nur Audio", "Audio only")
                                    subtitle: Ctrl.airPlayReceiverActive === "audio"
                                        ? win.tr("Empfang aktiv", "Reception active")
                                        : (Ctrl.airPlayReceiverAudioAvailable
                                            ? win.tr("Über Shairport Sync empfangen", "Receive via Shairport Sync")
                                            : win.tr("Shairport Sync ist nicht installiert", "Shairport Sync is not installed"))
                                    actionText: Ctrl.airPlayReceiverActive === "audio"
                                        ? win.tr("Beenden", "Stop")
                                        : win.tr("Starten", "Start")
                                    actionPrimary: Ctrl.airPlayReceiverActive === "audio"
                                    actionEnabled: Ctrl.airPlayReceiverActive === "audio" || (Ctrl.airPlayReceiverAudioAvailable && !Ctrl.airPlayBusy)
                                    showDivider: true
                                    onActionClicked: {
                                        if (Ctrl.airPlayReceiverActive === "audio") Ctrl.airPlayReceiverStop()
                                        else Ctrl.airPlayReceiverStart("audio")
                                    }
                                }
                            }

                            Item {
                                width: parent.width
                                height: airPlayInfoRow.implicitHeight + 18
                                Row {
                                    id: airPlayInfoRow
                                    y: 18
                                    width: parent.width
                                    spacing: 8
                                    FinnIcon {
                                        name: "info"
                                        size: 15
                                        tint: FinnTheme.dim
                                        anchors.verticalCenter: airPlayInfoText.verticalCenter
                                    }
                                    Text {
                                        id: airPlayInfoText
                                        width: Math.max(0, parent.width - 23)
                                        text: Ctrl.airPlayReceiverActive.length > 0
                                            ? win.tr((Ctrl.airPlayReceiverActive === "mirror" ? "Bildschirm und Audio" : "Nur Audio") + " ist aktiv. Beende die Sitzung, um zu wechseln.",
                                                     (Ctrl.airPlayReceiverActive === "mirror" ? "Screen and audio" : "Audio only") + " is active. Stop the session to switch.")
                                            : win.tr("Es kann immer nur eine AirPlay-Sitzung aktiv sein.", "Only one AirPlay session can be active at a time.")
                                        color: FinnTheme.dim
                                        font.family: win.textFont
                                        font.pixelSize: 13
                                        wrapMode: Text.Wrap
                                    }
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 8
                    z: 40
                    visible: win.dragActive
                    radius: 22
                    color: FinnTheme.withAlpha(FinnTheme.tile, 0.94)
                    border.color: FinnTheme.withAlpha(FinnTheme.accent, 0.55)
                    border.width: 1.5
                    Column {
                        anchors.centerIn: parent
                        spacing: 8
                        HandshakeGesture {
                            width: 190
                            height: 146
                            anchors.horizontalCenter: parent.horizontalCenter
                            pose: "receive"
                            loop: true
                            ink: FinnTheme.ink
                            motionEnabled: !win.reducedMotion
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: win.tr("Zum Hinzufügen loslassen", "Release to add")
                            color: FinnTheme.ink
                            font.family: win.displayFont
                            font.pixelSize: 22
                            font.weight: Font.DemiBold
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: win.tr("Dateien werden zu Handshake hinzugefügt.", "Files will be added to Handshake.")
                            color: FinnTheme.dim
                            font.family: win.textFont
                            font.pixelSize: 14
                        }
                    }
                }
            }
        }

        Rectangle {
            anchors.fill: parent
            z: 50
            visible: win.anyPopupVisible
            color: FinnTheme.withAlpha("#111111", 0.07)
            opacity: win.anyPopupVisible ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 150 } }
            MouseArea {
                anchors.fill: parent
                onClicked: win.closePopups()
            }
        }

        Item {
            id: popupLayer
            anchors.fill: parent
            z: 60
            visible: win.anyPopupVisible

            SheetCard {
                id: pickerCard
                shown: win.pickerOpen
                anchors.centerIn: parent
                width: Math.min(660, parent.width - 28)
                height: Math.min(520, parent.height - 72)
                onVisibleChanged: if (visible) Qt.callLater(function() { pickerFilterInput.forceActiveFocus() })

                Column {
                    id: pickerCol
                    readonly property real sidePad: win.compactWidth ? 16 : 24
                    anchors.fill: parent
                    anchors.leftMargin: sidePad
                    anchors.rightMargin: sidePad
                    anchors.topMargin: win.compactWidth ? 24 : 28
                    anchors.bottomMargin: win.compactWidth ? 16 : 24
                    spacing: 12

                    Item {
                        id: pickerHeader
                        width: parent.width
                        height: 32
                        SheetTitle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: 36
                            anchors.rightMargin: 36
                            anchors.verticalCenter: parent.verticalCenter
                            text: win.pickerFolderMode
                                ? win.tr("Ordner auswählen", "Choose folder")
                                : win.tr("Dateien auswählen", "Choose files")
                        }
                        SheetClose {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.rightMargin: win.compactWidth ? -8 : -14
                            onClicked: win.closePicker()
                        }
                    }

                    Row {
                        id: pickerPathRow
                        width: parent.width
                        height: 34
                        spacing: 8
                        FinnIconButton {
                            id: pickerBack
                            iconName: "arrow-left"
                            buttonSize: 32
                            iconSize: 15
                            radius: 16
                            enabled: win.pickerPath !== win.pickerParent
                            tooltipText: win.tr("Übergeordneter Ordner", "Parent folder")
                            onClicked: win.loadPickerFolder(win.pickerParent)
                        }
                        Rectangle {
                            width: Math.max(0, pickerPathRow.width - pickerBack.width - pickerFilterBox.width - 16)
                            height: 32
                            radius: 16
                            color: FinnTheme.surfaceInput
                            border.color: FinnTheme.hair
                            border.width: 1
                            Text {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 12
                                verticalAlignment: Text.AlignVCenter
                                text: win.prettifyPickerPath(win.pickerPath)
                                color: FinnTheme.ink
                                font.family: win.textFont
                                font.pixelSize: 12
                                elide: Text.ElideMiddle
                            }
                        }
                        Rectangle {
                            id: pickerFilterBox
                            width: 138
                            height: 32
                            radius: 16
                            color: FinnTheme.surfaceInput
                            border.color: FinnTheme.hair
                            border.width: 1
                            Row {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 8
                                spacing: 6
                                FinnIcon {
                                    name: "search-01"
                                    size: 13
                                    tint: FinnTheme.mute
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                                TextInput {
                                    id: pickerFilterInput
                                    width: Math.max(0, parent.width - 19)
                                    height: parent.height
                                    verticalAlignment: TextInput.AlignVCenter
                                    color: FinnTheme.ink
                                    font.family: win.textFont
                                    font.pixelSize: 12
                                    selectByMouse: true
                                    clip: true
                                    text: win.pickerFilter
                                    onTextChanged: win.pickerFilter = text
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: parent.text.length === 0
                                        text: win.tr("Filtern", "Filter")
                                        color: FinnTheme.mute
                                        font.family: win.textFont
                                        font.pixelSize: 12
                                    }
                                }
                            }
                        }
                    }

                    Row {
                        id: pickerBody
                        width: parent.width
                        height: Math.max(120, pickerCol.height - pickerHeader.height - pickerPathRow.height - pickerFooter.height - pickerCol.spacing * 3)
                        spacing: 12

                        SheetScroll {
                            width: win.compactWidth ? 112 : 132
                            height: parent.height
                            contentHeight: pickerPlacesCol.implicitHeight
                            Column {
                                id: pickerPlacesCol
                                width: parent.width
                                spacing: 2
                                Repeater {
                                    model: win.pickerPlaces
                                    delegate: Rectangle {
                                        id: pickerPlace
                                        readonly property bool active: win.pickerPath === String(modelData.path || "")
                                        width: pickerPlacesCol.width
                                        height: 34
                                        radius: 10
                                        activeFocusOnTab: true
                                        Accessible.role: Accessible.Button
                                        Accessible.name: win.placeLabel(String(modelData.id || ""))
                                        Keys.onSpacePressed: win.loadPickerFolder(String(modelData.path || ""))
                                        Keys.onReturnPressed: win.loadPickerFolder(String(modelData.path || ""))
                                        Keys.onEnterPressed: win.loadPickerFolder(String(modelData.path || ""))
                                        color: pickerPlace.active
                                            ? FinnTheme.withAlpha(FinnTheme.accent, FinnTheme.dark ? 0.22 : 0.10)
                                            : (placeMa.containsMouse ? FinnTheme.surfaceInput : "transparent")
                                        border.color: pickerPlace.activeFocus ? FinnTheme.accent : "transparent"
                                        border.width: pickerPlace.activeFocus ? 1 : 0
                                        Row {
                                            anchors.fill: parent
                                            anchors.leftMargin: 10
                                            anchors.rightMargin: 8
                                            spacing: 8
                                            FinnIcon {
                                                name: win.placeIcon(String(modelData.id || ""))
                                                size: 14
                                                tint: pickerPlace.active ? FinnTheme.accent : FinnTheme.dim
                                                anchors.verticalCenter: parent.verticalCenter
                                            }
                                            Text {
                                                width: Math.max(0, parent.width - 22)
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: win.placeLabel(String(modelData.id || ""))
                                                color: pickerPlace.active ? FinnTheme.accent : FinnTheme.ink
                                                font.family: win.textFont
                                                font.pixelSize: 12
                                                font.weight: pickerPlace.active ? Font.Medium : Font.Normal
                                                elide: Text.ElideRight
                                            }
                                        }
                                        MouseArea {
                                            id: placeMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: win.loadPickerFolder(String(modelData.path || ""))
                                        }
                                    }
                                }
                            }
                        }

                        Rectangle {
                            width: 1
                            height: parent.height
                            color: FinnTheme.hair
                        }

                        Item {
                            width: Math.max(0, parent.width - (win.compactWidth ? 112 : 132) - 1 - 24)
                            height: parent.height
                            SheetScroll {
                                anchors.fill: parent
                                contentHeight: pickerEntriesCol.implicitHeight
                                Column {
                                    id: pickerEntriesCol
                                    width: parent.width
                                    spacing: 2
                                    Repeater {
                                        model: win.pickerVisibleEntries()
                                        delegate: Item {
                                            id: pickerEntry
                                            readonly property bool selected: !!win.pickerSelection[String(modelData.path || "")]
                                            width: pickerEntriesCol.width
                                            height: 40
                                            activeFocusOnTab: true
                                            Accessible.role: modelData.isDir ? Accessible.Button : Accessible.CheckBox
                                            Accessible.name: String(modelData.name || "")
                                            Accessible.checked: pickerEntry.selected
                                            Keys.onSpacePressed: win.togglePickerEntry(modelData)
                                            Keys.onReturnPressed: win.togglePickerEntry(modelData)
                                            Keys.onEnterPressed: win.togglePickerEntry(modelData)
                                            Rectangle {
                                                anchors.fill: parent
                                                radius: 10
                                                color: pickerEntry.selected
                                                    ? FinnTheme.withAlpha(FinnTheme.accent, FinnTheme.dark ? 0.22 : 0.10)
                                                    : (entryMa.containsMouse || pickerEntry.activeFocus ? FinnTheme.surfaceInput : "transparent")
                                                border.color: pickerEntry.selected
                                                    ? FinnTheme.withAlpha(FinnTheme.accent, 0.38)
                                                    : (pickerEntry.activeFocus ? FinnTheme.accent : "transparent")
                                                border.width: 1
                                            }
                                            Row {
                                                anchors.fill: parent
                                                anchors.leftMargin: 10
                                                anchors.rightMargin: 10
                                                spacing: 10
                                                Item {
                                                    width: 18
                                                    height: 18
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    Rectangle {
                                                        visible: !modelData.isDir
                                                        anchors.fill: parent
                                                        radius: 6
                                                        color: pickerEntry.selected ? FinnTheme.accent : "transparent"
                                                        border.color: pickerEntry.selected ? FinnTheme.accent : FinnTheme.hair
                                                        border.width: 1
                                                        FinnIcon {
                                                            anchors.centerIn: parent
                                                            visible: pickerEntry.selected
                                                            name: "check"
                                                            size: 11
                                                            tint: "#FFFFFF"
                                                        }
                                                    }
                                                }
                                                FinnSquircle {
                                                    width: 28
                                                    height: 28
                                                    radius: 9
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    color: FinnTheme.dark
                                                        ? FinnTheme.withAlpha(FinnTheme.accent, 0.20)
                                                        : FinnTheme.withAlpha(FinnTheme.accent, 0.10)
                                                    borderWidth: 0
                                                    specularRim: false
                                                    FinnIcon {
                                                        anchors.centerIn: parent
                                                        name: modelData.isDir ? "folder" : "file-text"
                                                        size: 14
                                                        tint: FinnTheme.accent
                                                    }
                                                }
                                                Text {
                                                    width: Math.max(0, parent.width - 18 - 10 - 28 - 10 - 58 - 16)
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: String(modelData.name || "")
                                                    color: FinnTheme.ink
                                                    font.family: win.textFont
                                                    font.pixelSize: 12
                                                    font.weight: pickerEntry.selected ? Font.Medium : Font.Normal
                                                    elide: Text.ElideRight
                                                }
                                                Item {
                                                    width: 58
                                                    height: parent.height
                                                    Text {
                                                        visible: !modelData.isDir
                                                        anchors.right: parent.right
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        text: win.formatBytes(modelData.size)
                                                        color: FinnTheme.mute
                                                        font.family: win.textFont
                                                        font.pixelSize: 12
                                                    }
                                                    FinnIcon {
                                                        visible: modelData.isDir
                                                        anchors.right: parent.right
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        name: "chevron-right"
                                                        size: 13
                                                        tint: FinnTheme.mute
                                                    }
                                                }
                                            }
                                            MouseArea {
                                                id: entryMa
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: win.togglePickerEntry(modelData)
                                            }
                                        }
                                    }
                                }
                            }
                            Text {
                                anchors.centerIn: parent
                                width: Math.max(0, parent.width - 24)
                                visible: pickerEntriesCol.count === 0
                                horizontalAlignment: Text.AlignHCenter
                                text: win.pickerError === "missing"
                                    ? win.tr("Dieser Ordner existiert nicht mehr.", "This folder no longer exists.")
                                    : (win.pickerError === "denied"
                                        ? win.tr("Kein Zugriff auf diesen Ordner.", "Can't open this folder.")
                                        : (win.pickerFilter.length > 0
                                            ? win.tr("Keine Treffer.", "No matches.")
                                            : (win.pickerFolderMode
                                                ? win.tr("Keine Unterordner.", "No subfolders.")
                                                : win.tr("Dieser Ordner ist leer.", "This folder is empty."))))
                                color: FinnTheme.dim
                                font.family: win.textFont
                                font.pixelSize: 12
                                wrapMode: Text.Wrap
                            }
                        }
                    }

                    Item {
                        id: pickerFooter
                        width: parent.width
                        height: 42
                        Text {
                            anchors.left: parent.left
                            anchors.right: pickerFooterButtons.left
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            text: win.pickerFolderMode
                                ? win.prettifyPickerPath(win.pickerPath)
                                : (win.pickerSelectedCount() > 0
                                    ? win.fileCountLabel(win.pickerSelectedCount()) + " " + win.tr("ausgewählt", "selected")
                                    : win.tr("Dateien auswählen", "Select files"))
                            color: FinnTheme.mute
                            font.family: win.textFont
                            font.pixelSize: 12
                            elide: Text.ElideMiddle
                        }
                        Row {
                            id: pickerFooterButtons
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 8
                            FinnButton {
                                text: win.tr("Abbrechen", "Cancel")
                                height: 42
                                implicitHeight: 42
                                radius: 21
                                onClicked: win.closePicker()
                            }
                            FinnButton {
                                text: win.pickerFolderMode
                                    ? win.tr("Ordner hinzufügen", "Add folder")
                                    : win.tr("Hinzufügen", "Add")
                                variant: "primary"
                                height: 42
                                implicitHeight: 42
                                radius: 21
                                enabled: win.pickerFolderMode
                                    ? win.pickerPath.length > 0
                                    : win.pickerSelectedCount() > 0
                                onClicked: win.confirmPicker()
                            }
                        }
                    }
                }
            }

            SheetCard {
                id: pairCard
                shown: win.pairingOpen
                anchors.centerIn: parent
                width: Math.min(396, parent.width - 28)
                height: Math.min(parent.height - 72, pairCol.implicitHeight + win.sheetPadTop + win.sheetPadBottom)
                Behavior on height {
                    enabled: !win.reducedMotion
                    NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
                }

                SheetScroll {
                    id: pairColScroll
                    anchors.fill: parent
                    contentHeight: pairCol.implicitHeight + win.sheetPadTop + win.sheetPadBottom
                    PairSheetColumn {
                        id: pairCol
                        x: win.sheetPadX
                        y: win.sheetPadTop
                        width: pairColScroll.width - 2 * win.sheetPadX
                    }
                }

                SheetClose {
                    anchors.top: parent.top
                    anchors.right: parent.right
                    anchors.topMargin: 10
                    anchors.rightMargin: 10
                    onClicked: win.closePopups()
                }
            }

            SheetCard {
                id: browserCard
                shown: win.browserPopupVisible
                anchors.centerIn: parent
                width: Math.min(396, parent.width - 28)
                height: Math.min(parent.height - 72, browserCol.implicitHeight + win.sheetPadTop + win.sheetPadBottom)
                Behavior on height {
                    enabled: !win.reducedMotion
                    NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
                }

                SheetScroll {
                    id: browserColScroll
                    anchors.fill: parent
                    contentHeight: browserCol.implicitHeight + win.sheetPadTop + win.sheetPadBottom
                    Column {
                        id: browserCol
                        x: win.sheetPadX
                        y: win.sheetPadTop
                        width: browserColScroll.width - 2 * win.sheetPadX
                        spacing: 0

                        SheetTitle {
                            text: win.tr("Im Browser teilen", "Share in browser")
                        }
                        Item { width: 1; height: 10 }
                        SheetNote {
                            text: win.tr("Scanne den QR-Code oder gib die Adresse und den Zugangscode im Browser ein.",
                                         "Scan the QR code or enter the address and access code in the browser.")
                        }
                        Item { width: 1; height: 16 }
                        QrTile {
                            visible: win.browserQrSource().length > 0
                            anchors.horizontalCenter: parent.horizontalCenter
                            source: win.browserQrSource()
                            qrSize: 158
                        }
                        Item { width: 1; height: 14 }
                        Rectangle {
                            width: parent.width
                            height: 38
                            radius: 12
                            color: FinnTheme.surfaceInput
                            Row {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 2
                                spacing: 7
                                FinnIcon {
                                    name: "globe"
                                    size: 15
                                    tint: FinnTheme.dim
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                                Text {
                                    width: Math.max(0, parent.width - 15 - 7 - browserCopy.width - 7 - 12)
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: Ctrl.browserShare.url || ""
                                    color: FinnTheme.ink
                                    font.family: win.textFont
                                    font.pixelSize: 13
                                    font.weight: Font.Medium
                                    elide: Text.ElideRight
                                }
                                FinnIconButton {
                                    id: browserCopy
                                    iconName: win.copiedValue === String((Ctrl.browserShare && Ctrl.browserShare.url) || "") ? "check" : "copy"
                                    buttonSize: 30
                                    iconSize: 14
                                    radius: 15
                                    anchors.verticalCenter: parent.verticalCenter
                                    tooltipText: win.tr("Adresse kopieren", "Copy address")
                                    onClicked: win.copyText(String((Ctrl.browserShare && Ctrl.browserShare.url) || ""))
                                }
                            }
                        }
                        Text {
                            visible: String((Ctrl.browserShare && Ctrl.browserShare.pin) || "").length > 0
                            width: parent.width
                            topPadding: 14
                            horizontalAlignment: Text.AlignHCenter
                            text: win.tr("Zugangscode", "Access code")
                            color: FinnTheme.dim
                            font.family: win.textFont
                            font.pixelSize: 12
                        }
                        Text {
                            visible: String((Ctrl.browserShare && Ctrl.browserShare.pin) || "").length > 0
                            width: parent.width
                            topPadding: 2
                            horizontalAlignment: Text.AlignHCenter
                            text: String((Ctrl.browserShare && Ctrl.browserShare.pin) || "")
                            color: FinnTheme.ink
                            font.family: win.displayFont
                            font.pixelSize: 30
                            font.weight: Font.DemiBold
                            font.letterSpacing: 1.5
                        }
                        Item { width: 1; height: 8 }
                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: win.tr("Gültig nur für diese Übertragung.", "Valid for this transfer only.")
                            color: FinnTheme.dim
                            font.family: win.textFont
                            font.pixelSize: 12
                        }
                        Item { width: 1; height: 18 }
                        Item {
                            width: parent.width
                            height: 42
                            Row {
                                anchors.centerIn: parent
                                spacing: 9
                                FinnButton {
                                    text: win.tr("Beenden", "Stop")
                                    variant: "secondary"
                                    height: 42
                                    implicitHeight: 42
                                    radius: 21
                                    onClicked: {
                                        Ctrl.stopBrowserShare()
                                        win.browserOpen = false
                                        win.browserStarting = false
                                    }
                                }
                                FinnButton {
                                    text: win.tr("Fertig", "Done")
                                    variant: "primary"
                                    height: 42
                                    implicitHeight: 42
                                    radius: 21
                                    onClicked: {
                                        win.browserOpen = false
                                        win.browserStarting = false
                                    }
                                }
                            }
                        }
                    }
                }

                SheetClose {
                    anchors.top: parent.top
                    anchors.right: parent.right
                    anchors.topMargin: 10
                    anchors.rightMargin: 10
                    onClicked: {
                        win.browserOpen = false
                        win.browserStarting = false
                    }
                }
            }

            SheetCard {
                id: qrCard
                shown: Ctrl.qrSendActive
                anchors.centerIn: parent
                width: Math.min(396, parent.width - 28)
                height: Math.min(parent.height - 72, qrCol.implicitHeight + win.sheetPadTop + win.sheetPadBottom)

                SheetScroll {
                    id: qrColScroll
                    anchors.fill: parent
                    contentHeight: qrCol.implicitHeight + win.sheetPadTop + win.sheetPadBottom
                    Column {
                        id: qrCol
                        x: win.sheetPadX
                        y: win.sheetPadTop
                        width: qrColScroll.width - 2 * win.sheetPadX
                        spacing: 0

                        SheetTitle {
                            text: win.tr("Quick Share", "Quick Share")
                        }
                        Item { width: 1; height: 10 }
                        SheetNote {
                            text: win.tr("Mit einem Android-Gerät scannen, um " +
                                       win.fileCountLabel((Ctrl.selectedFiles || []).length) + " auszuwählen.",
                                       "Scan with an Android device to pick " +
                                       win.fileCountLabel((Ctrl.selectedFiles || []).length) + ".")
                        }
                        Item { width: 1; height: 16 }
                        QrTile {
                            visible: Ctrl.qrSendImage.length > 0
                            anchors.horizontalCenter: parent.horizontalCenter
                            source: Ctrl.qrSendImage
                            qrSize: 158
                        }
                        Text {
                            visible: Ctrl.qrSendImage.length === 0
                            width: parent.width
                            topPadding: 24
                            bottomPadding: 24
                            horizontalAlignment: Text.AlignHCenter
                            text: win.tr("QR-Code wird erstellt …", "Creating QR code …")
                            color: FinnTheme.dim
                            font.family: win.textFont
                            font.pixelSize: 13
                        }
                        Item { width: 1; height: 12 }
                        SheetNote {
                            text: win.tr("Mit der Kamera des Android- oder Samsung-Geräts scannen. Der Code ist nur kurz gültig.",
                                         "Scan with the camera on the Android or Samsung device. The code is valid for a short time.")
                        }
                        Item { width: 1; height: 18 }
                        Item {
                            width: parent.width
                            height: 42
                            Row {
                                anchors.centerIn: parent
                                spacing: 9
                                FinnButton {
                                    text: win.tr("Abbrechen", "Cancel")
                                    variant: "secondary"
                                    height: 42
                                    implicitHeight: 42
                                    radius: 21
                                    onClicked: Ctrl.cancelQuickShareQr()
                                }
                                FinnButton {
                                    text: win.tr("Fertig", "Done")
                                    variant: "primary"
                                    height: 42
                                    implicitHeight: 42
                                    radius: 21
                                    onClicked: Ctrl.cancelQuickShareQr()
                                }
                            }
                        }
                    }
                }

                SheetClose {
                    anchors.top: parent.top
                    anchors.right: parent.right
                    anchors.topMargin: 10
                    anchors.rightMargin: 10
                    onClicked: Ctrl.cancelQuickShareQr()
                }
            }

            SheetCard {
                id: relayCard
                shown: Ctrl.relayPromptVisible
                anchors.centerIn: parent
                width: Math.min(396, parent.width - 28)
                height: Math.min(parent.height - 72, relayCol.implicitHeight + win.sheetPadTop + win.sheetPadBottom)

                SheetScroll {
                    id: relayColScroll
                    anchors.fill: parent
                    contentHeight: relayCol.implicitHeight + win.sheetPadTop + win.sheetPadBottom
                    Column {
                        id: relayCol
                        x: win.sheetPadX
                        y: win.sheetPadTop
                        width: relayColScroll.width - 2 * win.sheetPadX
                        spacing: 0

                        FinnIcon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            name: "internet"
                            size: 38
                            tint: FinnTheme.ink
                        }
                        Item { width: 1; height: 12 }
                        SheetTitle {
                            text: win.tr("Über ein Relay senden?", "Send via relay?")
                        }
                        Item { width: 1; height: 10 }
                        SheetNote {
                            text: {
                                const target = String((Ctrl.relayPrompt && Ctrl.relayPrompt.name) || "")
                                if (target.length > 0)
                                    return win.tr("Eine direkte Verbindung zu " + target + " ist nicht möglich. Ein Relay kann die verschlüsselten Daten weiterleiten. Langsamer; Relays sehen Zeitpunkt und Datenmenge, nicht den Inhalt.",
                                                  "A direct connection to " + target + " isn't possible. A relay can forward the encrypted data. Slower; relays see timing and size, not content.")
                                return win.tr("Eine direkte Verbindung ist nicht möglich. Ein Relay kann die verschlüsselten Daten weiterleiten. Langsamer; Relays sehen Zeitpunkt und Datenmenge, nicht den Inhalt.",
                                              "A direct connection isn't possible. A relay can forward the encrypted data. Slower; relays see timing and size, not content.")
                            }
                        }
                        Text {
                            visible: String((Ctrl.relayPrompt && Ctrl.relayPrompt.name) || "").length > 0
                            width: parent.width
                            topPadding: 10
                            horizontalAlignment: Text.AlignHCenter
                            text: ((Ctrl.relayPrompt && Ctrl.relayPrompt.name) || "") + " · " +
                                  ((Ctrl.relayPrompt && Ctrl.relayPrompt.files) || 0) + " " +
                                  win.tr("Datei(en)", "file(s)") + ", " +
                                  ((Ctrl.relayPrompt && Ctrl.relayPrompt.totalSize) || "")
                            color: FinnTheme.mute
                            font.family: win.textFont
                            font.pixelSize: 12
                            wrapMode: Text.Wrap
                        }
                        Item { width: 1; height: 20 }
                        Item {
                            width: parent.width
                            height: 42
                            Row {
                                anchors.centerIn: parent
                                spacing: 9
                                FinnButton {
                                    text: win.tr("Abbrechen", "Cancel")
                                    variant: "secondary"
                                    height: 42
                                    implicitHeight: 42
                                    radius: 21
                                    onClicked: Ctrl.cancelRelaySend()
                                }
                                FinnButton {
                                    text: win.tr("Erlauben", "Allow")
                                    iconName: "check"
                                    variant: "primary"
                                    height: 42
                                    implicitHeight: 42
                                    radius: 21
                                    onClicked: Ctrl.confirmRelaySend()
                                }
                            }
                        }
                    }
                }

                SheetClose {
                    anchors.top: parent.top
                    anchors.right: parent.right
                    anchors.topMargin: 10
                    anchors.rightMargin: 10
                    onClicked: Ctrl.cancelRelaySend()
                }
            }
        }

        DropArea {
            anchors.fill: parent
            z: 70
            onEntered: win.dragActive = true
            onExited: win.dragActive = false
            onDropped: function(drop) {
                win.dragActive = false
                const paths = win.pathsFromUrls(drop.urls)
                if (paths.length > 0) Ctrl.addPaths(paths)
            }
        }
    }

    Window {
        id: progressWindow
        width: 392
        height: 160
        minimumWidth: 392
        maximumWidth: 392
        minimumHeight: 160
        maximumHeight: 160
        visible: !win.visible && !win.pairOnly && Ctrl.activeTransfers && progressWindow.job !== null
        transientParent: null
        flags: Qt.Window | Qt.FramelessWindowHint
        color: "transparent"
        title: "Handshake"
        x: win.x + win.width - width + 2
        y: win.y + win.height - height + 2

        readonly property var job: win.activeJob()

        FinnGlassPanel {
            anchors.fill: parent
            anchors.margins: 14
            radius: 24
            fillColor: win.glassFill
            borderColor: win.sheetBorder
            borderWidth: 1
            outerShadow: true
            backdropBlur: true

            MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }

            Row {
                anchors.fill: parent
                anchors.leftMargin: 15
                anchors.rightMargin: 15
                anchors.topMargin: 15
                anchors.bottomMargin: 15
                spacing: 12

                HandshakeGesture {
                    width: 84
                    height: 65
                    anchors.verticalCenter: parent.verticalCenter
                    pose: progressWindow.job && progressWindow.job.state === "waiting" ? "receive" : "send"
                    loop: true
                    ink: FinnTheme.ink
                    motionEnabled: !win.reducedMotion
                }

                Column {
                    width: Math.max(0, parent.width - 84 - 12)
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 0

                    Row {
                        width: parent.width
                        Text {
                            width: Math.max(0, parent.width - progressPct.width - 8)
                            anchors.verticalCenter: parent.verticalCenter
                            text: progressWindow.job
                                ? (progressWindow.job.state === "waiting"
                                    ? win.tr("Wartet auf " + (progressWindow.job.to || "Gerät"),
                                             "Waiting for " + (progressWindow.job.to || "device"))
                                    : win.tr("An " + (progressWindow.job.to || "Gerät"),
                                             "Sending to " + (progressWindow.job.to || "device")))
                                : ""
                            color: FinnTheme.ink
                            font.family: win.textFont
                            font.pixelSize: 14
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }
                        Text {
                            id: progressPct
                            anchors.verticalCenter: parent.verticalCenter
                            text: Math.round(win.jobProgress(progressWindow.job) * 100) + " %"
                            color: FinnTheme.accent
                            font.family: win.displayFont
                            font.pixelSize: 18
                            font.weight: Font.DemiBold
                        }
                    }
                    Item { width: 1; height: 3 }
                    Text {
                        width: parent.width
                        text: progressWindow.job ? ((progressWindow.job.items || []).join(", ")) : ""
                        color: FinnTheme.dim
                        font.family: win.textFont
                        font.pixelSize: 12
                        elide: Text.ElideRight
                    }
                    Item { width: 1; height: 8 }
                    Rectangle {
                        width: parent.width
                        height: 4
                        radius: 2
                        color: FinnTheme.surfaceInput
                        Rectangle {
                            width: parent.width * win.jobProgress(progressWindow.job)
                            height: parent.height
                            radius: 2
                            color: FinnTheme.accent
                            Behavior on width {
                                enabled: !win.reducedMotion
                                NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                            }
                        }
                    }
                    Item { width: 1; height: 8 }
                    Row {
                        width: parent.width
                        spacing: 8
                        Text {
                            width: Math.max(0, parent.width - progressCancel.width - 8)
                            anchors.verticalCenter: parent.verticalCenter
                            text: progressWindow.job ? (progressWindow.job.progressText || "") : ""
                            color: FinnTheme.dim
                            font.family: win.textFont
                            font.pixelSize: 12
                            elide: Text.ElideRight
                        }
                        FinnButton {
                            id: progressCancel
                            visible: progressWindow.job &&
                                (progressWindow.job.state === "running" || progressWindow.job.state === "waiting")
                            text: win.tr("Abbrechen", "Cancel")
                            variant: "secondary"
                            height: 34
                            implicitHeight: 34
                            radius: 17
                            onClicked: if (progressWindow.job) Ctrl.cancelJob(progressWindow.job.id)
                        }
                    }
                }
            }
        }
    }

    // Standalone code pairing window: Quick Settings actions must never reveal
    // the whole Handshake app behind the pairing sheet.
    Window {
        id: pairWindow
        visible: win.pairOnly && win.pairingOpen
        width: 448
        height: Math.min(700, Math.max(300, pairOnlyScroll.contentHeight + 28))
        minimumWidth: 448
        maximumWidth: 448
        transientParent: null
        flags: Qt.Window | Qt.FramelessWindowHint
        color: "transparent"
        title: "Handshake"

        onVisibleChanged: {
            if (visible) {
                requestActivate()
                Qt.callLater(function() {
                    if (win.pairingMode === "enter") pairOnlyCol.focusCode()
                })
            }
        }
        onClosing: function(close) {
            if (Ctrl.pairingActive) Ctrl.cancelWirePairing()
            close.accepted = true
            Qt.quit()
        }
        Connections {
            target: win
            function onPairingModeChanged() {
                if (pairWindow.visible && win.pairingMode === "enter")
                    Qt.callLater(function() { pairOnlyCol.focusCode() })
            }
        }
        Shortcut {
            sequence: "Escape"
            enabled: pairWindow.visible
            onActivated: win.closePopups()
        }

        SheetCard {
            id: pairOnlyCard
            shown: pairWindow.visible
            anchors.centerIn: parent
            width: Math.min(420, parent.width - 28)
            height: Math.min(parent.height - 28, pairOnlyScroll.contentHeight + 28)

            SheetScroll {
                id: pairOnlyScroll
                anchors.fill: parent
                contentHeight: pairOnlyCol.implicitHeight + win.sheetPadTop + win.sheetPadBottom
                PairSheetColumn {
                    id: pairOnlyCol
                    x: win.sheetPadX
                    y: win.sheetPadTop
                    width: pairOnlyScroll.width - 2 * win.sheetPadX
                }
            }

            SheetClose {
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.topMargin: 10
                anchors.rightMargin: 10
                onClicked: win.closePopups()
            }
        }
    }

    // Incoming offer window (independent from the main window)
    Window {
        id: offerWindow
        width: 528
        height: Math.min(760, offerCol.implicitHeight + 48) + 28
        minimumWidth: 528
        maximumWidth: 528
        visible: Ctrl.offers.length > 0
        transientParent: null
        flags: Qt.Window | Qt.FramelessWindowHint
        color: "transparent"
        title: "Handshake"

        readonly property var offer: Ctrl.offers.length > 0 ? Ctrl.offers[0] : null
        readonly property int selectedCount: win.selectedOfferIds(offer).length

        function bringForward() {
            offerWindow.raise()
            offerWindow.requestActivate()
        }
        onVisibleChanged: if (visible && offer) {
            win.offerSelection = ({})
            win.lastOfferId = offer.id
            Qt.callLater(offerWindow.bringForward)
        }
        Connections {
            target: Ctrl
            function onChanged() {
                if (offerWindow.offer && offerWindow.offer.id !== win.lastOfferId) {
                    win.offerSelection = ({})
                    win.lastOfferId = offerWindow.offer.id
                    if (offerWindow.visible) Qt.callLater(offerWindow.bringForward)
                }
            }
        }

        FinnGlassPanel {
            anchors.fill: parent
            anchors.margins: 14
            radius: 24
            fillColor: win.glassFill
            borderColor: win.sheetBorder
            borderWidth: 1
            outerShadow: true
            backdropBlur: true

            MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }

            Column {
                id: offerCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.leftMargin: 24
                anchors.rightMargin: 24
                anchors.topMargin: 24
                spacing: 0

                Row {
                    width: parent.width
                    spacing: 12
                    HandshakeGesture {
                        width: 132
                        height: 101
                        pose: "receive"
                        loop: true
                        ink: FinnTheme.ink
                        motionEnabled: !win.reducedMotion
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Column {
                        width: Math.max(0, parent.width - 132 - 12 - offerClose.width - 10)
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4
                        Text {
                            width: parent.width
                            text: offerWindow.offer
                                ? win.tr((offerWindow.offer.from || "Gerät") + " möchte " +
                                         win.fileCountLabel((offerWindow.offer.files || []).length) + " senden",
                                         (offerWindow.offer.from || "Device") + " wants to send " +
                                         win.fileCountLabel((offerWindow.offer.files || []).length))
                                : ""
                            color: FinnTheme.ink
                            font.family: win.displayFont
                            font.pixelSize: 22
                            font.weight: Font.DemiBold
                            font.letterSpacing: -0.7
                            wrapMode: Text.Wrap
                        }
                        Text {
                            width: parent.width
                            text: offerWindow.offer
                                ? (offerWindow.offer.protocolLabel + " · " + (offerWindow.offer.totalSizeText || ""))
                                : ""
                            color: FinnTheme.dim
                            font.family: win.textFont
                            font.pixelSize: 13
                            elide: Text.ElideRight
                        }
                    }
                    FinnIconButton {
                        id: offerClose
                        iconName: "x"
                        buttonSize: 32
                        iconSize: 16
                        radius: 16
                        anchors.verticalCenter: parent.verticalCenter
                        tooltipText: win.tr("Ablehnen", "Decline")
                        onClicked: if (offerWindow.offer) Ctrl.answerOffer(offerWindow.offer.id, false, [])
                    }
                }

                Item { width: 1; height: 12 }
                Rectangle { width: parent.width; height: 1; color: FinnTheme.hair }
                Item { width: 1; height: 6 }

                SheetScroll {
                    width: parent.width
                    height: Math.min(268, Math.max(54, offerFileList.implicitHeight))
                    contentHeight: offerFileList.implicitHeight
                    Column {
                        id: offerFileList
                        width: parent.width
                        Repeater {
                            model: offerWindow.offer ? offerWindow.offer.files : []
                            delegate: Item {
                                readonly property bool checked: win.offerSelection[modelData.id] !== false
                                width: offerFileList.width
                                height: 54
                                Rectangle {
                                    anchors.top: parent.top
                                    width: parent.width
                                    height: 1
                                    color: FinnTheme.hair
                                    visible: index > 0
                                }
                                Rectangle {
                                    anchors.fill: parent
                                    color: offerHover.hovered ? FinnTheme.surfaceInput : "transparent"
                                }
                                Row {
                                    anchors.fill: parent
                                    anchors.leftMargin: 4
                                    anchors.rightMargin: 4
                                    spacing: 12
                                    Rectangle {
                                        width: 32
                                        height: 32
                                        radius: 9
                                        anchors.verticalCenter: parent.verticalCenter
                                        color: FinnTheme.surfaceInput
                                        FinnIcon {
                                            anchors.centerIn: parent
                                            name: "file-text"
                                            size: 18
                                            tint: FinnTheme.dim
                                        }
                                    }
                                    Text {
                                        width: Math.max(0, parent.width - 32 - 12 - offerSize.width - 12 - 18 - 16)
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: modelData.name || ""
                                        color: FinnTheme.ink
                                        font.family: win.textFont
                                        font.pixelSize: 14
                                        elide: Text.ElideRight
                                    }
                                    Text {
                                        id: offerSize
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: modelData.sizeText || ""
                                        color: FinnTheme.mute
                                        font.family: win.textFont
                                        font.pixelSize: 13
                                    }
                                    Rectangle {
                                        width: 18
                                        height: 18
                                        radius: 6
                                        anchors.verticalCenter: parent.verticalCenter
                                        color: parent.parent.checked ? FinnTheme.accent : "transparent"
                                        border.color: parent.parent.checked ? FinnTheme.accent : FinnTheme.hair
                                        border.width: 1
                                        FinnIcon {
                                            anchors.centerIn: parent
                                            visible: win.offerSelection[modelData.id] !== false
                                            name: "check"
                                            size: 11
                                            tint: "#FFFFFF"
                                        }
                                    }
                                }
                                MouseArea {
                                    id: offerHover
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: win.toggleOfferFile(modelData.id, win.offerSelection[modelData.id] === false)
                                }
                            }
                        }
                    }
                }

                Item { width: 1; height: 6 }
                Text {
                    visible: offerWindow.offer && offerWindow.offer.partialAllowed
                    width: parent.width
                    bottomPadding: 6
                    text: win.tr("Du kannst auch nur einzelne Dateien annehmen.", "You can also accept only some files.")
                    color: FinnTheme.dim
                    font.family: win.textFont
                    font.pixelSize: 12
                    wrapMode: Text.Wrap
                }
                Row {
                    width: parent.width
                    spacing: 7
                    FinnIcon {
                        name: "folder"
                        size: 15
                        tint: FinnTheme.dim
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        width: Math.max(0, parent.width - 22)
                        anchors.verticalCenter: parent.verticalCenter
                        text: win.tr("Speichert in " + ((offerWindow.offer && offerWindow.offer.downloadDir) || Ctrl.downloadDir || "Downloads/finnshare"),
                                     "Saves to " + ((offerWindow.offer && offerWindow.offer.downloadDir) || Ctrl.downloadDir || "Downloads/finnshare"))
                        color: FinnTheme.mute
                        font.family: win.textFont
                        font.pixelSize: 12
                        elide: Text.ElideMiddle
                    }
                }
                Item { width: 1; height: 16 }
                Row {
                    width: parent.width
                    spacing: 9
                    Item { width: Math.max(0, parent.width - offerDecline.width - offerAccept.width - 18); height: 1 }
                    FinnButton {
                        id: offerDecline
                        text: win.tr("Ablehnen", "Decline")
                        variant: "secondary"
                        height: 42
                        implicitHeight: 42
                        radius: 21
                        onClicked: if (offerWindow.offer) Ctrl.answerOffer(offerWindow.offer.id, false, [])
                    }
                    FinnButton {
                        id: offerAccept
                        text: offerWindow.selectedCount > 0
                            ? win.tr(offerWindow.selectedCount === 1 ? "1 Datei annehmen" : offerWindow.selectedCount + " Dateien annehmen",
                                     "Accept " + win.fileCountLabel(offerWindow.selectedCount))
                            : win.tr("Annehmen", "Accept")
                        iconName: "download"
                        variant: "primary"
                        height: 42
                        implicitHeight: 42
                        radius: 21
                        enabled: offerWindow.selectedCount > 0
                        onClicked: if (offerWindow.offer)
                            Ctrl.answerOffer(offerWindow.offer.id, true, win.selectedOfferIds(offerWindow.offer))
                    }
                }
            }
        }
    }
}
