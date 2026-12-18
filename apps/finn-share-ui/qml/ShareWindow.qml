import QtQuick
import QtQuick.Window
import QtQuick.Controls
import QtQuick.Effects
import FinnUI 1.0

FinnApplicationWindow {
    id: win

    width: (FinnLaunchWidth > 0 ? FinnLaunchWidth : 720)
    height: (FinnLaunchHeight > 0 ? FinnLaunchHeight : 660)
    minimumWidth: 480
    minimumHeight: 520
    appTitle: "FinnShare"
    pageTitle: Ctrl.mode === "airplay" ? tr("Streamen", "Stream") : tr("Teilen", "Share")
    navItems: []
    showSidebarSearch: false

    readonly property bool english: (Qt.locale().name || "").toLowerCase().indexOf("en") === 0
    function tr(de, en) { return english ? en : de }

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
    property bool noticeVisible: false
    property string noticeTitle: ""
    property string noticeBody: ""
    property string noticeTone: "success"
    property bool pickerOpen: false
    property bool pickerFolderMode: false
    property string pickerPath: ""
    property string pickerParent: ""
    property string pickerError: ""
    property string pickerFilter: ""
    property var pickerEntries: []
    property var pickerSelection: ({})
    property var pickerPlaces: []

    readonly property bool browserPopupVisible: win.browserOpen &&
        !!Ctrl.browserShare && String(Ctrl.browserShare.url || "").length > 0
    readonly property bool anyPopupVisible: Ctrl.relayPromptVisible || win.pairingOpen ||
        win.browserPopupVisible || Ctrl.qrSendActive || win.pickerOpen
    readonly property color popupFill: FinnTheme.dark
        ? FinnTheme.withAlpha("#171B24", 0.96)
        : FinnTheme.withAlpha("#FFFFFF", 0.97)

    Timer {
        id: noticeTimer
        interval: 5200
        onTriggered: win.noticeVisible = false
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
        return list.filter(d => String(d.name || "").toLowerCase().indexOf(q) >= 0)
    }

    function browserQrSource() {
        const svg = (Ctrl.browserShare && Ctrl.browserShare.svg) ? String(Ctrl.browserShare.svg) : ""
        if (svg.length === 0) return ""
        try { return "data:image/svg+xml;base64," + Qt.btoa(svg) }
        catch (e) { return "" }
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
                if (j.state === "done" && prev !== undefined) {
                    const target = j.to || tr("Gerät", "device")
                    win.noticeTitle = tr("An " + target + " gesendet", "Sent to " + target)
                    win.noticeBody = (j.items || []).join(", ").slice(0, 52)
                    win.noticeTone = "success"
                    win.noticeVisible = true
                    noticeTimer.restart()
                } else if (j.state === "failed" && prev !== undefined) {
                    win.noticeTitle = tr("Übertragung fehlgeschlagen", "Transfer failed")
                    win.noticeBody = j.error || (j.to || "")
                    win.noticeTone = "danger"
                    win.noticeVisible = true
                    noticeTimer.restart()
                }
                map[j.id] = j.state
            }
            if (j.state === "done") finished = true
            if (j.state === "failed") failed = true
        }
        jobStates = map
        if (win.sharePhase === "sending" && !Ctrl.activeTransfers) {
            if (list.length > 0 && (finished || failed)) win.sharePhase = failed && !finished ? "compose" : "sent"
            else if (list.length === 0) win.sharePhase = "compose"
        }
    }

    function deviceIcon(device) {
        const text = ((device && device.badges) ? device.badges.join(" ") : "").toLowerCase()
        if (text.indexOf("quick") >= 0 || text.indexOf("android") >= 0) return "smartphone"
        if (text.indexOf("airdrop") >= 0 || text.indexOf("apple") >= 0 || text.indexOf("mac") >= 0) return "laptop"
        if (text.indexOf("windows") >= 0 || text.indexOf("desktop") >= 0) return "monitor"
        if (text.indexOf("airplay") >= 0 || text.indexOf("tv") >= 0) return "tv"
        if (text.indexOf("localsend") >= 0) return "tablet"
        const name = String(device && device.name || "").toLowerCase()
        if (name.indexOf("mac") >= 0 || name.indexOf("book") >= 0) return "laptop"
        if (name.indexOf("pc") >= 0 || name.indexOf("windows") >= 0) return "monitor"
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
        win.sharePhase = "sending"
        for (let i = 0; i < keys.length; ++i) {
            Ctrl.selectDevice(keys[i])
            Ctrl.requestSend(keys[i])
        }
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
        if (id === "music") return "file-text"
        if (id === "videos") return "file-text"
        if (id === "root") return "monitor"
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

    function openPairingShow() {
        win.pairingOpen = true
        win.pairingMode = "show"
        Ctrl.startWirePairing()
    }
    function openPairingEnter() {
        win.pairingOpen = true
        win.pairingMode = "enter"
        win.joinCode = ""
    }
    function openPairingChoose() {
        win.pairingOpen = true
        win.pairingMode = "choose"
    }
    function closePopups() {
        if (win.pickerOpen) { win.closePicker(); return }
        if (Ctrl.qrSendActive) { Ctrl.cancelQuickShareQr(); return }
        if (win.browserOpen) { win.browserOpen = false; return }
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
        win.joinCode = ""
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

    Component.onCompleted: {
        if (Ctrl.offerOnly) win.visible = false
        if (Ctrl.startAction === "pair-show") win.openPairingShow()
        if (Ctrl.startAction === "pair-enter") win.openPairingEnter()
    }

    Connections {
        target: Ctrl
        function onToast(message, severity) { if (message.length > 0) win.showToast(win.localizedMessage(message), severity || "info") }
        function onCloseAfterBackgroundWork() { if (!win.visible) Qt.quit() }
        function onActivationRequested(mode, paths) {
            if (!Ctrl.offerOnly) { win.visible = true; win.requestActivate() }
            if (mode === "pair-show") win.openPairingShow()
            if (mode === "pair-enter") win.openPairingEnter()
        }
        function onOfferOnlyChanged() { if (Ctrl.offerOnly) win.visible = false }
        function onChanged() {
            win.maybeQuitOfferOnly()
            win.scanJobs()
            if (Ctrl.pairingActive && !win.pairingOpen) {
                win.pairingOpen = true
                win.pairingMode = Ctrl.pairingRole === "joiner" ? "enter" : "show"
            }
            if ((Ctrl.browserShare && Ctrl.browserShare.url || "").length > 0) win.browserOpen = true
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

    headerActions: [
        Row {
            spacing: 8
            anchors.verticalCenter: parent.verticalCenter

            FinnSquircle {
                width: 28
                height: 28
                radius: 8
                anchors.verticalCenter: parent.verticalCenter
                color: FinnTheme.withAlpha(FinnTheme.accent, FinnTheme.dark ? 0.20 : 0.10)
                borderWidth: 0
                Image {
                    anchors.centerIn: parent
                    width: 18
                    height: 18
                    sourceSize.width: 36
                    sourceSize.height: 36
                    source: "qrc:/icons/finnshare.svg"
                    fillMode: Image.PreserveAspectFit
                }
            }

            FinnIconButton {
                iconName: "settings-03"
                buttonSize: 30
                iconSize: 17
                anchors.verticalCenter: parent.verticalCenter
                tooltipText: win.tr("FinnOS-Einstellungen öffnen", "Open FinnOS Settings")
                onClicked: Ctrl.openSettings()
            }
        }
    ]

    component QrTile: FinnSquircle {
        id: qrRoot
        property string source: ""
        property real qrSize: 158
        width: qrSize + 28
        height: width
        radius: 20
        color: "#FFFFFF"
        borderColor: FinnTheme.dark ? "#3A4354" : "#DDE3EC"
        borderWidth: 1
        specularRim: false
        Image {
            anchors.centerIn: parent
            width: qrRoot.qrSize
            height: qrRoot.qrSize
            sourceSize.width: qrRoot.qrSize * 2
            sourceSize.height: qrRoot.qrSize * 2
            source: qrRoot.source
            fillMode: Image.PreserveAspectFit
            smooth: true
            mipmap: true
        }
    }

    component ModalHeader: Item {
        id: modalHeader
        property string heading: ""
        signal closed()
        width: parent ? parent.width : 360
        height: 30
        Text {
            anchors.centerIn: parent
            width: Math.min(implicitWidth, parent.width - 72)
            horizontalAlignment: Text.AlignHCenter
            text: modalHeader.heading
            color: FinnTheme.ink
            font.family: FinnTheme.fontFamily
            font.pixelSize: 16
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
        FinnIconButton {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            iconName: "x"
            buttonSize: 28
            iconSize: 14
            tooltipText: win.tr("Schließen", "Close")
            onClicked: modalHeader.closed()
        }
    }

    component ModeSwitch: Item {
        id: modeSwitch
        readonly property bool streaming: Ctrl.mode === "airplay"
        readonly property real shareWidth: shareLabel.implicitWidth + 26
        readonly property real streamWidth: streamLabel.implicitWidth + 26
        width: shareWidth + streamWidth + 6
        height: 32
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: modeSwitch.streaming
            ? win.tr("Modus Streamen", "Stream mode")
            : win.tr("Modus Teilen", "Share mode")
        Keys.onSpacePressed: Ctrl.mode = modeSwitch.streaming ? "share" : "airplay"
        Keys.onReturnPressed: Ctrl.mode = modeSwitch.streaming ? "share" : "airplay"
        Keys.onEnterPressed: Ctrl.mode = modeSwitch.streaming ? "share" : "airplay"

        Rectangle {
            anchors.fill: parent
            radius: 10
            color: FinnTheme.surfaceInput
            border.color: FinnTheme.hair
            border.width: 1
        }
        Rectangle {
            id: modeThumb
            y: 2
            height: 28
            radius: 8
            color: FinnTheme.accent
            width: modeSwitch.streaming ? modeSwitch.streamWidth : modeSwitch.shareWidth
            x: modeSwitch.streaming ? 2 + modeSwitch.shareWidth + 2 : 2
            Behavior on x { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }
            Behavior on width { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }
        }
        Text {
            id: shareLabel
            x: 2 + (modeSwitch.shareWidth - implicitWidth) / 2
            anchors.verticalCenter: parent.verticalCenter
            text: win.tr("Teilen", "Share")
            color: modeSwitch.streaming ? FinnTheme.ink : FinnTheme.fill
            font.family: FinnTheme.fontFamily
            font.pixelSize: 13
            font.weight: Font.Medium
            Behavior on color { ColorAnimation { duration: 150 } }
        }
        Text {
            id: streamLabel
            x: 2 + modeSwitch.shareWidth + 2 + (modeSwitch.streamWidth - implicitWidth) / 2
            anchors.verticalCenter: parent.verticalCenter
            text: win.tr("Streamen", "Stream")
            color: modeSwitch.streaming ? FinnTheme.fill : FinnTheme.ink
            font.family: FinnTheme.fontFamily
            font.pixelSize: 13
            font.weight: Font.Medium
            Behavior on color { ColorAnimation { duration: 150 } }
        }
        Rectangle {
            visible: modeSwitch.activeFocus
            anchors.fill: parent
            anchors.margins: -3
            radius: 13
            color: "transparent"
            border.color: FinnTheme.accent
            border.width: 2
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: function(mouse) {
                if (mouse.x < 2 + modeSwitch.shareWidth + 1) Ctrl.mode = "share"
                else Ctrl.mode = "airplay"
            }
        }
    }

    component AirPlayRow: Item {
        id: airRow
        property string iconName: "tv"
        property string title: ""
        property string subtitle: ""
        property string actionText: ""
        property bool actionEnabled: true
        property bool actionPrimary: true
        property bool actionVisible: true
        signal actionClicked()
        width: parent ? parent.width : 360
        height: 64
        FinnSquircle {
            anchors.fill: parent
            radius: 14
            color: FinnTheme.tile
            borderColor: FinnTheme.hair
            borderWidth: 1
            specularRim: false
        }
        Row {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 10
            spacing: 12
            FinnSquircle {
                width: 38
                height: 38
                radius: 11
                anchors.verticalCenter: parent.verticalCenter
                color: FinnTheme.withAlpha(FinnTheme.accent, FinnTheme.dark ? 0.22 : 0.10)
                borderWidth: 0
                FinnIcon {
                    anchors.centerIn: parent
                    name: airRow.iconName
                    size: 18
                    tint: FinnTheme.accent
                }
            }
            Column {
                width: Math.max(0, parent.width - 38 - airAction.width - 24)
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2
                Text {
                    width: parent.width
                    text: airRow.title
                    color: FinnTheme.ink
                    font.family: FinnTheme.fontFamily
                    font.pixelSize: 13
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                }
                Text {
                    width: parent.width
                    text: airRow.subtitle
                    color: FinnTheme.dim
                    font.family: FinnTheme.fontFamily
                    font.pixelSize: 11
                    elide: Text.ElideRight
                }
            }
            FinnButton {
                id: airAction
                visible: airRow.actionVisible
                text: airRow.actionText
                enabled: airRow.actionEnabled
                variant: airRow.actionPrimary ? "primary" : "secondary"
                implicitHeight: 30
                anchors.verticalCenter: parent.verticalCenter
                onClicked: airRow.actionClicked()
            }
        }
    }

    DropArea {
        anchors.fill: parent
        onEntered: win.dragActive = true
        onExited: win.dragActive = false
        onDropped: function(drop) {
            win.dragActive = false
            const paths = win.pathsFromUrls(drop.urls)
            if (paths.length > 0) Ctrl.addPaths(paths)
        }
    }

    Item {
        id: contentRoot
        anchors.fill: parent

        ModeSwitch {
            id: topModeSwitch
            anchors.horizontalCenter: parent.horizontalCenter
            y: 0
            z: 30
        }

        // The page content, captured and blurred while a popup is open.
        Item {
            id: mainContent
            anchors.fill: parent
            layer.enabled: win.anyPopupVisible
            layer.effect: MultiEffect {
                autoPaddingEnabled: false
                blurEnabled: true
                blur: 1.0
                blurMax: 28
                blurMultiplier: 1.0
                saturation: 1.0
                brightness: 1.0
                contrast: 1.0
            }

            // ---- Share mode ------------------------------------------------
            Item {
                anchors.fill: parent
                visible: Ctrl.mode !== "airplay"

                // Empty state: centered in the whole content area.
                Item {
                    anchors.fill: parent
                    visible: (Ctrl.selectedFiles || []).length === 0

                    Column {
                        anchors.centerIn: parent
                        width: Math.min(460, parent.width - 32)
                        spacing: 14

                        FinnSquircle {
                            width: 64
                            height: 64
                            radius: 18
                            anchors.horizontalCenter: parent.horizontalCenter
                            color: win.dragActive
                                ? FinnTheme.withAlpha(FinnTheme.accent, FinnTheme.dark ? 0.26 : 0.16)
                                : FinnTheme.withAlpha(FinnTheme.accent, FinnTheme.dark ? 0.18 : 0.10)
                            borderWidth: 0
                            Image {
                                anchors.centerIn: parent
                                width: 32
                                height: 32
                                sourceSize.width: 64
                                sourceSize.height: 64
                                source: "qrc:/icons/finnshare.svg"
                                fillMode: Image.PreserveAspectFit
                            }
                        }
                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: win.dragActive ? win.tr("Loslassen zum Hinzufügen", "Drop to add files")
                                : win.tr("Was möchtest du teilen?", "What do you want to share?")
                            color: FinnTheme.ink
                            font.family: FinnTheme.fontFamily
                            font.pixelSize: 19
                            font.weight: Font.DemiBold
                        }
                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: win.tr("Wähle Dateien oder einen Ordner. Danach siehst du Geräte in deiner Nähe.",
                                        "Choose files or a folder. Nearby devices appear after that.")
                            color: FinnTheme.dim
                            font.family: FinnTheme.fontFamily
                            font.pixelSize: 13
                            wrapMode: Text.Wrap
                        }
                        Row {
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: 10
                            FinnButton {
                                text: win.tr("Dateien auswählen", "Choose files")
                                variant: "primary"
                                iconName: "folder-plus"
                                implicitHeight: 38
                                onClicked: win.openPicker(false)
                            }
                            FinnButton {
                                text: win.tr("Ordner auswählen", "Choose folder")
                                iconName: "folder"
                                implicitHeight: 38
                                onClicked: win.openPicker(true)
                            }
                        }
                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: win.tr("Oder Dateien hierher ziehen", "Or drag files here")
                            color: FinnTheme.mute
                            font.family: FinnTheme.fontFamily
                            font.pixelSize: 12
                        }
                    }
                }

                // Compose: files on top, devices in the middle, actions at the bottom.
                Item {
                    id: composeView
                    anchors.fill: parent
                    visible: (Ctrl.selectedFiles || []).length > 0 && win.sharePhase === "compose"
                    readonly property real columnWidth: Math.min(600, width)

                    // Chosen files: compact strip with a correctly sized list.
                    FinnGlassPanel {
                        id: filesCard
                        width: composeView.columnWidth
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.top: parent.top
                        anchors.topMargin: 46
                        height: win.filesExpanded
                            ? Math.min(260, filesCardCol.implicitHeight + 24)
                            : 58
                        radius: 14
                        fillColor: FinnTheme.tile
                        borderColor: FinnTheme.hair
                        borderWidth: 1
                        specularRim: false

                                Column {
                                    id: filesCardCol
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.top: parent.top
                                    anchors.margins: 12
                                    spacing: win.filesExpanded ? 10 : 0

                                    Row {
                                        width: parent.width
                                        height: 34
                                        spacing: 10

                                        FinnSquircle {
                                            width: 34
                                            height: 34
                                            radius: 10
                                            anchors.verticalCenter: parent.verticalCenter
                                            color: FinnTheme.withAlpha(FinnTheme.accent, FinnTheme.dark ? 0.22 : 0.10)
                                            borderWidth: 0
                                            FinnIcon {
                                                anchors.centerIn: parent
                                                name: "folder"
                                                size: 17
                                                tint: FinnTheme.accent
                                            }
                                        }
                                        Column {
                                            width: Math.max(0, parent.width - 34 - fileButtons.width - 20)
                                            anchors.verticalCenter: parent.verticalCenter
                                            spacing: 1
                                            Text {
                                                width: parent.width
                                                text: win.fileCountLabel((Ctrl.selectedFiles || []).length) +
                                                      " · " + win.formatBytes(Ctrl.selectedBytes)
                                                color: FinnTheme.ink
                                                font.family: FinnTheme.fontFamily
                                                font.pixelSize: 13
                                                font.weight: Font.Medium
                                                elide: Text.ElideRight
                                            }
                                            Text {
                                                width: parent.width
                                                text: (Ctrl.selectedFiles || []).map(f => f.name || "").join(", ")
                                                color: FinnTheme.dim
                                                font.family: FinnTheme.fontFamily
                                                font.pixelSize: 12
                                                elide: Text.ElideRight
                                            }
                                        }
                                        Row {
                                            id: fileButtons
                                            anchors.verticalCenter: parent.verticalCenter
                                            spacing: 4
                                            FinnIconButton {
                                                iconName: "chevron-right"
                                                buttonSize: 26
                                                iconSize: 14
                                                rotation: win.filesExpanded ? 90 : 0
                                                tooltipText: win.filesExpanded
                                                    ? win.tr("Dateiliste einklappen", "Collapse file list")
                                                    : win.tr("Dateiliste anzeigen", "Show file list")
                                                onClicked: win.filesExpanded = !win.filesExpanded
                                            }
                                            FinnButton {
                                                text: win.tr("Hinzufügen", "Add")
                                                implicitHeight: 26
                                                onClicked: win.openPicker(false)
                                            }
                                            FinnButton {
                                                text: win.tr("Leeren", "Clear")
                                                variant: "ghost"
                                                implicitHeight: 26
                                                onClicked: {
                                                    win.filesExpanded = false
                                                    Ctrl.clearFiles()
                                                    win.selectedDeviceKeys = []
                                                }
                                            }
                                        }
                                    }

                                    Rectangle {
                                        visible: win.filesExpanded
                                        width: parent.width
                                        height: 1
                                        color: FinnTheme.hair
                                    }

                                    Flickable {
                                        visible: win.filesExpanded
                                        width: parent.width
                                        height: Math.min(180, innerFiles.implicitHeight)
                                        contentHeight: innerFiles.implicitHeight
                                        clip: true
                                        boundsBehavior: Flickable.StopAtBounds
                                        Column {
                                            id: innerFiles
                                            width: parent.width
                                            Repeater {
                                                model: Ctrl.selectedFiles || []
                                                delegate: Row {
                                                    width: innerFiles.width
                                                    height: 32
                                                    spacing: 8
                                                    FinnIcon {
                                                        name: modelData.isDir ? "folder" : "file-text"
                                                        size: 15
                                                        tint: FinnTheme.dim
                                                        anchors.verticalCenter: parent.verticalCenter
                                                    }
                                                    Text {
                                                        width: Math.max(0, parent.width - 110)
                                                        text: modelData.name || ""
                                                        color: FinnTheme.ink
                                                        font.family: FinnTheme.fontFamily
                                                        font.pixelSize: 12
                                                        elide: Text.ElideRight
                                                        anchors.verticalCenter: parent.verticalCenter
                                                    }
                                                    Item { width: 1; height: 1 }
                                                    Text {
                                                        width: 58
                                                        horizontalAlignment: Text.AlignRight
                                                        text: modelData.sizeText || win.formatBytes(modelData.size)
                                                        color: FinnTheme.mute
                                                        font.family: FinnTheme.fontFamily
                                                        font.pixelSize: 11
                                                        anchors.verticalCenter: parent.verticalCenter
                                                    }
                                                    FinnIconButton {
                                                        iconName: "x"
                                                        buttonSize: 22
                                                        iconSize: 11
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        tooltipText: win.tr("Datei entfernen", "Remove file")
                                                        onClicked: Ctrl.removeFile(index)
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                    Item {
                        id: composeMiddle
                        width: composeView.columnWidth
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.top: filesCard.bottom
                        anchors.topMargin: 14
                        anchors.bottom: composeBottom.top
                        anchors.bottomMargin: 12

                        Flickable {
                            id: nearbyFlick
                            anchors.fill: parent
                            clip: true
                            contentWidth: width
                            contentHeight: Math.max(height, nearbyCol.implicitHeight)
                            boundsBehavior: Flickable.StopAtBounds

                            Column {
                                id: nearbyCol
                                width: nearbyFlick.width
                                spacing: 10

                            // Nearby header and search.
                            Row {
                                id: nearbyHeaderRow
                                width: parent.width
                                height: 28
                                spacing: 8
                                Text {
                                    text: win.tr("In der Nähe", "Nearby")
                                    color: FinnTheme.ink
                                    font.family: FinnTheme.fontFamily
                                    font.pixelSize: 14
                                    font.weight: Font.Medium
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.max(0, parent.width - searchBox.width - refreshBtn.width - 16)
                                }
                                Rectangle {
                                    id: searchBox
                                    width: 124
                                    height: 28
                                    radius: 8
                                    color: FinnTheme.surfaceInput
                                    border.color: FinnTheme.hair
                                    border.width: 1
                                    anchors.verticalCenter: parent.verticalCenter
                                    Row {
                                        anchors.fill: parent
                                        anchors.leftMargin: 8
                                        spacing: 6
                                        FinnIcon {
                                            name: "search-01"
                                            size: 12
                                            tint: FinnTheme.mute
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                        TextInput {
                                            width: Math.max(0, parent.width - 24)
                                            height: parent.height
                                            verticalAlignment: TextInput.AlignVCenter
                                            color: FinnTheme.ink
                                            font.family: FinnTheme.fontFamily
                                            font.pixelSize: 12
                                            selectByMouse: true
                                            clip: true
                                            text: win.deviceFilter
                                            onTextChanged: win.deviceFilter = text
                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                visible: parent.text.length === 0
                                                text: win.tr("Suchen", "Search")
                                                color: FinnTheme.mute
                                                font.family: FinnTheme.fontFamily
                                                font.pixelSize: 12
                                            }
                                        }
                                    }
                                }
                                FinnIconButton {
                                    id: refreshBtn
                                    iconName: "refresh"
                                    buttonSize: 26
                                    iconSize: 13
                                    tooltipText: win.tr("Geräte suchen", "Search devices")
                                    anchors.verticalCenter: parent.verticalCenter
                                    onClicked: Ctrl.refreshDevices(true)
                                }
                            }

                            // Flat 2D radar for up to six devices.
                            Item {
                                id: deviceRadar
                                width: parent.width
                                height: 292
                                visible: win.filteredDevices().length > 0 || win.deviceFilter.length > 0
                                readonly property var allDevices: win.filteredDevices()
                                readonly property var shownDevices: allDevices.slice(0, 6)
                                readonly property var extraDevices: allDevices.slice(6)
                                readonly property real cx: width / 2
                                readonly property real cy: 140
                                readonly property real rx: Math.max(140, width / 2 - 88)
                                readonly property real ry: 82
                                readonly property var slotAngles: [-150, -90, -30, 30, 90, 150]
                                function slotX(i) { return cx + rx * Math.cos(slotAngles[i % 6] * Math.PI / 180) }
                                function slotY(i) { return cy + ry * Math.sin(slotAngles[i % 6] * Math.PI / 180) }

                                Repeater {
                                    model: 3
                                    delegate: Rectangle {
                                        width: 96 + index * 76
                                        height: width
                                        radius: width / 2
                                        color: "transparent"
                                        border.width: 1
                                        border.color: FinnTheme.withAlpha(FinnTheme.accent, 0.12 - index * 0.025)
                                        x: deviceRadar.cx - width / 2
                                        y: deviceRadar.cy - height / 2
                                    }
                                }

                                FinnSquircle {
                                    width: 48
                                    height: 48
                                    radius: 24
                                    x: deviceRadar.cx - 24
                                    y: deviceRadar.cy - 24
                                    color: FinnTheme.tile
                                    borderColor: FinnTheme.accent
                                    borderWidth: 2
                                    specularRim: false
                                    FinnIcon {
                                        anchors.centerIn: parent
                                        name: "monitor"
                                        size: 19
                                        tint: FinnTheme.accent
                                    }
                                }
                                Text {
                                    x: deviceRadar.cx - 90
                                    y: deviceRadar.cy + 28
                                    width: 180
                                    horizontalAlignment: Text.AlignHCenter
                                    text: Ctrl.aliasName.length > 0 ? Ctrl.aliasName : win.tr("Dieses Gerät", "This device")
                                    color: FinnTheme.ink
                                    font.family: FinnTheme.fontFamily
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }
                                Text {
                                    visible: Ctrl.aliasName.length > 0
                                    x: deviceRadar.cx - 60
                                    y: deviceRadar.cy + 42
                                    width: 120
                                    horizontalAlignment: Text.AlignHCenter
                                    text: win.tr("Dieses Gerät", "This device")
                                    color: FinnTheme.mute
                                    font.family: FinnTheme.fontFamily
                                    font.pixelSize: 10
                                }

                                Repeater {
                                    model: deviceRadar.shownDevices
                                    delegate: Item {
                                        readonly property bool selected: win.isDeviceSelected(modelData.key)
                                        readonly property real px: deviceRadar.slotX(index)
                                        readonly property real py: deviceRadar.slotY(index)
                                        width: 108
                                        height: 92
                                        x: px - 54
                                        y: py - 25

                                        FinnSquircle {
                                            width: selected ? 54 : 48
                                            height: width
                                            radius: width / 2
                                            x: 54 - width / 2
                                            y: selected ? 0 : 3
                                            color: selected
                                                ? FinnTheme.withAlpha(FinnTheme.accent, FinnTheme.dark ? 0.24 : 0.12)
                                                : FinnTheme.tile
                                            borderColor: selected ? FinnTheme.accent : FinnTheme.hair
                                            borderWidth: selected ? 2 : 1
                                            specularRim: false
                                            opacity: modelData.online === false ? 0.5 : 1.0
                                            FinnIcon {
                                                anchors.centerIn: parent
                                                name: win.deviceIcon(modelData)
                                                size: selected ? 23 : 20
                                                tint: selected ? FinnTheme.accent : FinnTheme.dim
                                            }
                                        }
                                        Text {
                                            y: 60
                                            width: parent.width
                                            horizontalAlignment: Text.AlignHCenter
                                            text: modelData.name || win.tr("Gerät", "Device")
                                            color: FinnTheme.ink
                                            font.family: FinnTheme.fontFamily
                                            font.pixelSize: 11
                                            font.weight: selected ? Font.DemiBold : Font.Medium
                                            elide: Text.ElideRight
                                        }
                                        Text {
                                            y: 75
                                            width: parent.width
                                            horizontalAlignment: Text.AlignHCenter
                                            text: selected ? win.tr("Ausgewählt", "Selected")
                                                : (modelData.online === false ? win.tr("Offline", "Offline") : win.deviceKind(modelData))
                                            color: selected ? FinnTheme.accent : FinnTheme.mute
                                            font.family: FinnTheme.fontFamily
                                            font.pixelSize: 10
                                            elide: Text.ElideRight
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            enabled: modelData.online !== false
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: win.toggleDevice(modelData.key)
                                        }
                                    }
                                }
                            }

                            Text {
                                visible: win.filteredDevices().length === 0
                                width: parent.width
                                height: Math.max(80, nearbyFlick.height - nearbyHeaderRow.height - 18)
                                verticalAlignment: Text.AlignVCenter
                                horizontalAlignment: Text.AlignHCenter
                                text: win.deviceFilter.length > 0
                                    ? win.tr("Keine Geräte passen zur Suche.", "No devices match the search.")
                                    : win.tr("Noch keine Geräte in der Nähe. Stelle sicher, dass beide Geräte im selben Netzwerk sind.",
                                             "No nearby devices yet. Make sure both devices are on the same network.")
                                color: FinnTheme.dim
                                font.family: FinnTheme.fontFamily
                                font.pixelSize: 12
                                wrapMode: Text.Wrap
                            }

                            // More than six devices: icon grid instead of a list.
                            Column {
                                visible: deviceRadar.extraDevices.length > 0
                                width: parent.width
                                spacing: 8
                                Text {
                                    text: win.tr("Weitere Geräte", "More devices")
                                    color: FinnTheme.mute
                                    font.family: FinnTheme.fontFamily
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }
                                Grid {
                                    width: parent.width
                                    columns: 4
                                    columnSpacing: 8
                                    rowSpacing: 8
                                    Repeater {
                                        model: deviceRadar.extraDevices
                                        delegate: Item {
                                            readonly property bool selected: win.isDeviceSelected(modelData.key)
                                            width: (deviceRadar.width - 24) / 4
                                            height: 88
                                            FinnSquircle {
                                                width: selected ? 50 : 46
                                                height: width
                                                radius: width / 2
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                y: 3
                                                color: selected
                                                    ? FinnTheme.withAlpha(FinnTheme.accent, FinnTheme.dark ? 0.24 : 0.12)
                                                    : FinnTheme.tile
                                                borderColor: selected ? FinnTheme.accent : FinnTheme.hair
                                                borderWidth: selected ? 2 : 1
                                                specularRim: false
                                                opacity: modelData.online === false ? 0.5 : 1.0
                                                FinnIcon {
                                                    anchors.centerIn: parent
                                                    name: win.deviceIcon(modelData)
                                                    size: selected ? 21 : 18
                                                    tint: selected ? FinnTheme.accent : FinnTheme.dim
                                                }
                                            }
                                            Text {
                                                y: 56
                                                width: parent.width
                                                horizontalAlignment: Text.AlignHCenter
                                                text: modelData.name || win.tr("Gerät", "Device")
                                                color: FinnTheme.ink
                                                font.family: FinnTheme.fontFamily
                                                font.pixelSize: 11
                                                font.weight: selected ? Font.DemiBold : Font.Medium
                                                elide: Text.ElideRight
                                            }
                                            Text {
                                                y: 71
                                                width: parent.width
                                                horizontalAlignment: Text.AlignHCenter
                                                text: selected ? win.tr("Ausgewählt", "Selected") : win.deviceKind(modelData)
                                                color: selected ? FinnTheme.accent : FinnTheme.mute
                                                font.family: FinnTheme.fontFamily
                                                font.pixelSize: 10
                                                elide: Text.ElideRight
                                            }
                                            MouseArea {
                                                anchors.fill: parent
                                                enabled: modelData.online !== false
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: win.toggleDevice(modelData.key)
                                            }
                                        }
                                    }
                                }
                            }

                            }
                        }
                    }

                    Item {
                        id: composeBottom
                        width: composeView.columnWidth
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 4
                        height: actionsRow.height + 12 + linksRow.height

                        // Primary actions.
                        Row {
                            id: actionsRow
                            width: parent.width
                            height: 40
                            spacing: 8
                                FinnButton {
                                    width: Math.max(0, parent.width - qrBtn.width - pairBtn.width - 16)
                                    height: 40
                                    text: win.primaryTargetLabel().length > 0 && win.selectedDeviceKeys.length > 0
                                        ? (win.selectedDeviceKeys.length > 1
                                            ? win.tr("An " + win.selectedDeviceKeys.length + " Geräte senden",
                                                     "Send to " + win.selectedDeviceKeys.length + " devices")
                                            : win.tr("An " + win.primaryTargetLabel() + " senden",
                                                     "Send to " + win.primaryTargetLabel()))
                                        : win.tr("Gerät auswählen", "Choose a device")
                                    variant: "primary"
                                    iconName: "forward"
                                    enabled: win.selectedDeviceKeys.length > 0 || Ctrl.selectedDeviceKey.length > 0
                                    onClicked: win.sendSelected()
                                }
                                FinnIconButton {
                                    id: qrBtn
                                    iconName: "grid"
                                    buttonSize: 40
                                    iconSize: 19
                                    tooltipText: win.tr("Quick Share QR", "Quick Share QR")
                                    anchors.verticalCenter: parent.verticalCenter
                                    onClicked: Ctrl.sendViaQuickShareQr()
                                }
                                FinnButton {
                                    id: pairBtn
                                    text: win.tr("Koppeln", "Pair")
                                    height: 40
                                    implicitHeight: 40
                                    anchors.verticalCenter: parent.verticalCenter
                                    onClicked: win.openPairingChoose()
                                }
                            }

                        // Secondary links, centered under the main actions.
                        Row {
                            id: linksRow
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom
                            height: 26
                            spacing: 20
                                Row {
                                    spacing: 6
                                    anchors.verticalCenter: parent.verticalCenter
                                    FinnIcon {
                                        name: "grid"
                                        size: 13
                                        tint: FinnTheme.mute
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                    Text {
                                        text: win.tr("Im Browser teilen", "Share in browser")
                                        color: FinnTheme.dim
                                        font.family: FinnTheme.fontFamily
                                        font.pixelSize: 12
                                        anchors.verticalCenter: parent.verticalCenter
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                Ctrl.shareViaBrowser()
                                                win.browserOpen = true
                                            }
                                        }
                                    }
                                }
                                Row {
                                    spacing: 6
                                    anchors.verticalCenter: parent.verticalCenter
                                    FinnIcon {
                                        name: "globe"
                                        size: 13
                                        tint: FinnTheme.mute
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                    Text {
                                        text: win.tr("Weboberfläche", "Web interface")
                                        color: FinnTheme.dim
                                        font.family: FinnTheme.fontFamily
                                        font.pixelSize: 12
                                        anchors.verticalCenter: parent.verticalCenter
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: Ctrl.openWebUi()
                                        }
                                    }
                                }
                            }
                        }
                    }

                // Sending stage: borderless, vertically centered.
                Item {
                    anchors.fill: parent
                    visible: win.sharePhase === "sending"
                    readonly property var job: win.activeJob()

                    Column {
                        anchors.centerIn: parent
                        width: Math.min(460, parent.width - 32)
                        spacing: 18

                        Item {
                            width: 88
                            height: 88
                            anchors.horizontalCenter: parent.horizontalCenter
                            Rectangle {
                                anchors.fill: parent
                                radius: width / 2
                                color: "transparent"
                                border.width: 1
                                border.color: FinnTheme.withAlpha(FinnTheme.accent, 0.22)
                            }
                            FinnSquircle {
                                width: 60
                                height: 60
                                radius: 30
                                anchors.centerIn: parent
                                color: FinnTheme.withAlpha(FinnTheme.accent, FinnTheme.dark ? 0.22 : 0.10)
                                borderWidth: 0
                                FinnIcon {
                                    anchors.centerIn: parent
                                    name: "smartphone"
                                    size: 26
                                    tint: FinnTheme.accent
                                }
                            }
                        }
                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: {
                                const job = win.activeJob()
                                const target = win.sendTargets.length > 0
                                    ? win.sendTargets
                                    : (Ctrl.selectedDeviceKey ? win.primaryTargetLabel() : win.tr("Gerät", "device"))
                                if (job && job.state === "waiting")
                                    return win.tr("Wartet auf " + (job.to || target), "Waiting for " + (job.to || target))
                                return win.tr("Wird an " + target + " gesendet", "Sending to " + target)
                            }
                            color: FinnTheme.ink
                            font.family: FinnTheme.fontFamily
                            font.pixelSize: 20
                            font.weight: Font.DemiBold
                            wrapMode: Text.Wrap
                        }
                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: win.sendSummary.length > 0
                                ? win.sendSummary
                                : (win.fileCountLabel((Ctrl.selectedFiles || []).length) + " · " + win.formatBytes(Ctrl.selectedBytes))
                            color: FinnTheme.dim
                            font.family: FinnTheme.fontFamily
                            font.pixelSize: 13
                        }
                        Column {
                            width: parent.width
                            spacing: 10
                            Rectangle {
                                width: parent.width
                                height: 8
                                radius: 4
                                color: FinnTheme.surfaceInput
                                Rectangle {
                                    width: parent.width * win.jobProgress(win.activeJob())
                                    height: parent.height
                                    radius: 4
                                    color: FinnTheme.accent
                                }
                            }
                            Row {
                                width: parent.width
                                Text {
                                    width: parent.width / 2
                                    text: win.activeJob() ? (win.activeJob().progressText || "") : ""
                                    color: FinnTheme.dim
                                    font.family: FinnTheme.fontFamily
                                    font.pixelSize: 12
                                    elide: Text.ElideRight
                                }
                                Text {
                                    width: parent.width / 2
                                    horizontalAlignment: Text.AlignRight
                                    text: Math.round(win.jobProgress(win.activeJob()) * 100) + " %"
                                    color: FinnTheme.dim
                                    font.family: FinnTheme.fontFamily
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                }
                            }
                        }
                        Row {
                            width: parent.width
                            spacing: 8
                            FinnButton {
                                width: (parent.width - 8) / 2
                                height: 38
                                text: win.tr("Im Hintergrund", "Continue in background")
                                onClicked: {
                                    win.visible = false
                                    Ctrl.setBackgroundNotice(true)
                                }
                            }
                            FinnButton {
                                width: (parent.width - 8) / 2
                                height: 38
                                text: win.tr("Abbrechen", "Cancel")
                                onClicked: {
                                    const j = win.activeJob()
                                    if (j) Ctrl.cancelJob(j.id)
                                    win.sharePhase = "compose"
                                }
                            }
                        }
                    }
                }

                // Sent stage: borderless, vertically centered.
                Item {
                    anchors.fill: parent
                    visible: win.sharePhase === "sent"

                    Column {
                        anchors.centerIn: parent
                        width: Math.min(460, parent.width - 32)
                        spacing: 18

                        Item {
                            width: 88
                            height: 88
                            anchors.horizontalCenter: parent.horizontalCenter
                            Rectangle {
                                anchors.fill: parent
                                radius: width / 2
                                color: "transparent"
                                border.width: 1
                                border.color: FinnTheme.withAlpha(FinnTheme.success, 0.22)
                            }
                            FinnSquircle {
                                width: 60
                                height: 60
                                radius: 30
                                anchors.centerIn: parent
                                color: FinnTheme.withAlpha(FinnTheme.success, 0.12)
                                borderWidth: 0
                                FinnIcon {
                                    anchors.centerIn: parent
                                    name: "check"
                                    size: 28
                                    tint: FinnTheme.success
                                }
                            }
                        }
                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: win.tr("An " + (win.sendTargets.length > 0 ? win.sendTargets : "Gerät") + " gesendet",
                                        "Sent to " + (win.sendTargets.length > 0 ? win.sendTargets : "device"))
                            color: FinnTheme.ink
                            font.family: FinnTheme.fontFamily
                            font.pixelSize: 20
                            font.weight: Font.DemiBold
                            wrapMode: Text.Wrap
                        }
                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: win.sendSummary
                            color: FinnTheme.dim
                            font.family: FinnTheme.fontFamily
                            font.pixelSize: 13
                        }
                        Row {
                            width: parent.width
                            spacing: 8
                            FinnButton {
                                width: (parent.width - 8) / 2
                                height: 38
                                text: win.tr("Weiter teilen", "Share more")
                                onClicked: {
                                    win.sharePhase = "compose"
                                    win.sendTargets = ""
                                    win.sendSummary = ""
                                }
                            }
                            FinnButton {
                                width: (parent.width - 8) / 2
                                height: 38
                                text: win.tr("Fertig", "Done")
                                variant: "primary"
                                onClicked: {
                                    win.sharePhase = "compose"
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

            // ---- Stream mode ------------------------------------------------
            Item {
                anchors.fill: parent
                visible: Ctrl.mode === "airplay"

                Flickable {
                    id: airFlick
                    anchors.fill: parent
                    anchors.topMargin: 42
                    clip: true
                    contentWidth: width
                    contentHeight: Math.max(height, airCol.implicitHeight + 32)
                    boundsBehavior: Flickable.StopAtBounds

                    Column {
                        id: airCol
                        width: Math.min(600, airFlick.width)
                        x: (airFlick.width - width) / 2
                        y: Math.max(8, (airFlick.height - airCol.implicitHeight) / 2)
                        spacing: 16

                        Row {
                            width: parent.width
                            height: 32
                            Text {
                                text: win.tr("An ein Gerät senden", "Send to a device")
                                color: FinnTheme.ink
                                font.family: FinnTheme.fontFamily
                                font.pixelSize: 16
                                font.weight: Font.DemiBold
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.max(0, parent.width - refreshAir.width - 12)
                            }
                            FinnButton {
                                id: refreshAir
                                text: Ctrl.airPlayBusy ? win.tr("Suche läuft…", "Searching…") : win.tr("Erneut suchen", "Search again")
                                implicitHeight: 30
                                enabled: !Ctrl.airPlayBusy
                                anchors.verticalCenter: parent.verticalCenter
                                onClicked: Ctrl.refreshAirPlay()
                            }
                        }

                        Text {
                            visible: Ctrl.airPlayError.length > 0
                            width: parent.width
                            text: Ctrl.airPlayError
                            color: FinnTheme.danger
                            font.family: FinnTheme.fontFamily
                            font.pixelSize: 12
                            wrapMode: Text.Wrap
                        }

                        Column {
                            width: parent.width
                            spacing: 8
                            Repeater {
                                model: Ctrl.airPlayReceivers
                                delegate: AirPlayRow {
                                    iconName: modelData.screen === false ? "volume-max" : "tv"
                                    title: modelData.name || "AirPlay"
                                    subtitle: modelData.screen === true ? win.tr("Bildschirm und Audio", "Screen and audio")
                                        : (modelData.screen === false ? win.tr("Nur Audio", "Audio only") : win.tr("Empfänger", "Receiver"))
                                    actionText: win.tr("Spiegeln", "Mirror")
                                    actionEnabled: Ctrl.airPlayMirrorAvailable && !Ctrl.airPlayBusy && (modelData.ip || "").length > 0
                                    onActionClicked: Ctrl.airPlayMirrorConnect(modelData.ip, 0, "")
                                }
                            }
                            Repeater {
                                model: Ctrl.airPlayMirrorDevices
                                delegate: AirPlayRow {
                                    iconName: "tv"
                                    title: modelData.name || "AirPlay"
                                    subtitle: modelData.ip || ""
                                    actionText: win.tr("Spiegeln", "Mirror")
                                    actionEnabled: Ctrl.airPlayMirrorAvailable && !Ctrl.airPlayBusy
                                    onActionClicked: Ctrl.airPlayMirrorConnect(modelData.ip, modelData.port || 0, "")
                                }
                            }
                            Repeater {
                                model: Ctrl.airPlaySpeakers
                                delegate: AirPlayRow {
                                    iconName: "volume-02"
                                    title: modelData.name || "AirPlay"
                                    subtitle: win.tr("Lautsprecher", "Speaker")
                                    actionText: win.tr("Abspielen", "Play")
                                    actionEnabled: !Ctrl.airPlayBusy
                                    onActionClicked: Ctrl.airPlaySpeakersPlay(modelData.id)
                                }
                            }
                        }

                        FinnGlassPanel {
                            visible: Ctrl.airPlayReceivers.length === 0 &&
                                Ctrl.airPlayMirrorDevices.length === 0 &&
                                Ctrl.airPlaySpeakers.length === 0
                            width: parent.width
                            height: 86
                            radius: 14
                            fillColor: FinnTheme.tile
                            borderColor: FinnTheme.hair
                            borderWidth: 1
                            specularRim: false
                            Row {
                                anchors.fill: parent
                                anchors.leftMargin: 14
                                anchors.rightMargin: 14
                                spacing: 12
                                FinnSquircle {
                                    width: 38
                                    height: 38
                                    radius: 11
                                    anchors.verticalCenter: parent.verticalCenter
                                    color: FinnTheme.withAlpha(FinnTheme.accent, FinnTheme.dark ? 0.22 : 0.10)
                                    borderWidth: 0
                                    FinnIcon {
                                        anchors.centerIn: parent
                                        name: "tv"
                                        size: 18
                                        tint: FinnTheme.accent
                                    }
                                }
                                Text {
                                    width: Math.max(0, parent.width - 50)
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: win.tr("Keine Empfänger gefunden. Apple TV oder AirPlay-Lautsprecher müssen im selben Netzwerk sichtbar sein.",
                                                 "No receivers found. Apple TV or AirPlay speakers must be visible on the same network.")
                                    color: FinnTheme.dim
                                    font.family: FinnTheme.fontFamily
                                    font.pixelSize: 12
                                    wrapMode: Text.Wrap
                                }
                            }
                        }

                        Rectangle {
                            width: parent.width
                            height: 1
                            color: FinnTheme.hair
                        }

                        Text {
                            text: win.tr("Auf diesem Gerät empfangen", "Receive on this device")
                            color: FinnTheme.ink
                            font.family: FinnTheme.fontFamily
                            font.pixelSize: 16
                            font.weight: Font.DemiBold
                        }

                        Column {
                            width: parent.width
                            spacing: 8
                            AirPlayRow {
                                iconName: "tv"
                                title: win.tr("Bildschirm und Audio", "Screen and audio")
                                subtitle: Ctrl.airPlayReceiverActive === "mirror"
                                    ? win.tr("UxPlay läuft", "UxPlay is running")
                                    : (Ctrl.airPlayReceiverMirrorAvailable
                                        ? win.tr("UxPlay ist verfügbar", "UxPlay is available")
                                        : win.tr("UxPlay ist nicht installiert", "UxPlay is not installed"))
                                actionText: Ctrl.airPlayReceiverActive === "mirror"
                                    ? win.tr("Stoppen", "Stop")
                                    : win.tr("Starten", "Start")
                                actionPrimary: Ctrl.airPlayReceiverActive !== "mirror"
                                actionEnabled: Ctrl.airPlayReceiverMirrorAvailable && !Ctrl.airPlayBusy
                                onActionClicked: {
                                    if (Ctrl.airPlayReceiverActive === "mirror") Ctrl.airPlayReceiverStop()
                                    else Ctrl.airPlayReceiverStart("mirror")
                                }
                            }
                            AirPlayRow {
                                iconName: "play"
                                title: win.tr("Nur Audio", "Audio only")
                                subtitle: Ctrl.airPlayReceiverActive === "audio"
                                    ? win.tr("Shairport Sync läuft", "Shairport Sync is running")
                                    : (Ctrl.airPlayReceiverAudioAvailable
                                        ? win.tr("Shairport Sync ist verfügbar", "Shairport Sync is available")
                                        : win.tr("Shairport Sync ist nicht installiert", "Shairport Sync is not installed"))
                                actionText: Ctrl.airPlayReceiverActive === "audio"
                                    ? win.tr("Stoppen", "Stop")
                                    : win.tr("Starten", "Start")
                                actionPrimary: Ctrl.airPlayReceiverActive !== "audio"
                                actionEnabled: Ctrl.airPlayReceiverAudioAvailable && !Ctrl.airPlayBusy
                                onActionClicked: {
                                    if (Ctrl.airPlayReceiverActive === "audio") Ctrl.airPlayReceiverStop()
                                    else Ctrl.airPlayReceiverStart("audio")
                                }
                            }
                        }
                    }
                }
            }
        }

        // ---- Real in-app blur behind popups, no dim scrim ----------------
        Item {
            id: blurBackdrop
            anchors.fill: parent
            visible: win.anyPopupVisible
            z: 50

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                onClicked: win.closePopups()
            }
        }

        // ---- Popups ------------------------------------------------------
        Item {
            id: popupLayer
            anchors.fill: parent
            z: 60
            visible: win.anyPopupVisible

            // Native file and folder chooser
            FinnGlassPanel {
                id: pickerCard
                visible: win.pickerOpen
                onVisibleChanged: if (visible) Qt.callLater(function() { pickerFilterInput.forceActiveFocus() })
                anchors.centerIn: parent
                width: Math.min(600, parent.width - 24)
                height: Math.min(500, parent.height - 24)
                radius: 20
                fillColor: win.popupFill
                borderColor: FinnTheme.dark ? FinnTheme.withAlpha("#FFFFFF", 0.16) : FinnTheme.withAlpha("#000000", 0.08)
                borderWidth: 1
                outerShadow: true
                backdropBlur: false

                MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }

                Column {
                    id: pickerCol
                    anchors.fill: parent
                    anchors.margins: 18
                    spacing: 12

                    ModalHeader {
                        id: pickerHeader
                        heading: win.pickerFolderMode
                            ? win.tr("Ordner auswählen", "Choose folder")
                            : win.tr("Dateien auswählen", "Choose files")
                        onClosed: win.closePicker()
                    }

                    Row {
                        id: pickerPathRow
                        width: parent.width
                        height: 34
                        spacing: 8
                        FinnIconButton {
                            id: pickerBack
                            iconName: "arrow-left"
                            buttonSize: 30
                            iconSize: 15
                            enabled: win.pickerPath !== win.pickerParent
                            tooltipText: win.tr("Übergeordneter Ordner", "Parent folder")
                            onClicked: win.loadPickerFolder(win.pickerParent)
                        }
                        Rectangle {
                            width: pickerPathRow.width - 30 - pickerFilterBox.width - 16
                            height: 32
                            radius: 8
                            color: FinnTheme.surfaceInput
                            border.color: FinnTheme.hair
                            border.width: 1
                            Text {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                verticalAlignment: Text.AlignVCenter
                                text: win.prettifyPickerPath(win.pickerPath)
                                color: FinnTheme.ink
                                font.family: FinnTheme.fontFamily
                                font.pixelSize: 12
                                elide: Text.ElideMiddle
                            }
                        }
                        Rectangle {
                            id: pickerFilterBox
                            width: 120
                            height: 32
                            radius: 8
                            color: FinnTheme.surfaceInput
                            border.color: FinnTheme.hair
                            border.width: 1
                            Row {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                spacing: 5
                                FinnIcon {
                                    name: "search-01"
                                    size: 12
                                    tint: FinnTheme.mute
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                                TextInput {
                                    id: pickerFilterInput
                                    width: Math.max(0, parent.width - 17)
                                    height: parent.height
                                    verticalAlignment: TextInput.AlignVCenter
                                    color: FinnTheme.ink
                                    font.family: FinnTheme.fontFamily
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
                                        font.family: FinnTheme.fontFamily
                                        font.pixelSize: 12
                                    }
                                }
                            }
                        }
                    }

                    Row {
                        id: pickerBody
                        width: parent.width
                        height: Math.max(120, pickerCol.height - pickerHeader.height -
                            pickerPathRow.height - pickerFooter.height - pickerCol.spacing * 3)
                        spacing: 12

                        Flickable {
                            width: 126
                            height: parent.height
                            clip: true
                            contentWidth: width
                            contentHeight: pickerPlacesCol.implicitHeight
                            boundsBehavior: Flickable.StopAtBounds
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
                                        height: 32
                                        radius: 8
                                        activeFocusOnTab: true
                                        Accessible.role: Accessible.Button
                                        Accessible.name: win.placeLabel(String(modelData.id || ""))
                                        Keys.onSpacePressed: win.loadPickerFolder(String(modelData.path || ""))
                                        Keys.onReturnPressed: win.loadPickerFolder(String(modelData.path || ""))
                                        Keys.onEnterPressed: win.loadPickerFolder(String(modelData.path || ""))
                                        color: active
                                            ? FinnTheme.withAlpha(FinnTheme.accent, FinnTheme.dark ? 0.22 : 0.10)
                                            : (placeMa.containsMouse ? FinnTheme.surfaceInput : "transparent")
                                        border.color: pickerPlace.activeFocus ? FinnTheme.accent : "transparent"
                                        border.width: pickerPlace.activeFocus ? 1 : 0
                                        Row {
                                            anchors.fill: parent
                                            anchors.leftMargin: 8
                                            anchors.rightMargin: 8
                                            spacing: 8
                                            FinnIcon {
                                                name: win.placeIcon(String(modelData.id || ""))
                                                size: 14
                                                tint: active ? FinnTheme.accent : FinnTheme.dim
                                                anchors.verticalCenter: parent.verticalCenter
                                            }
                                            Text {
                                                width: Math.max(0, parent.width - 22)
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: win.placeLabel(String(modelData.id || ""))
                                                color: active ? FinnTheme.accent : FinnTheme.ink
                                                font.family: FinnTheme.fontFamily
                                                font.pixelSize: 12
                                                font.weight: active ? Font.Medium : Font.Normal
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
                            width: parent.width - 126 - 1 - 24
                            height: parent.height

                            Flickable {
                                anchors.fill: parent
                                clip: true
                                contentWidth: width
                                contentHeight: pickerEntriesCol.implicitHeight
                                boundsBehavior: Flickable.StopAtBounds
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
                                            height: 38
                                            activeFocusOnTab: true
                                            Accessible.role: modelData.isDir ? Accessible.Button : Accessible.CheckBox
                                            Accessible.name: String(modelData.name || "")
                                            Accessible.checked: pickerEntry.selected
                                            Keys.onSpacePressed: win.togglePickerEntry(modelData)
                                            Keys.onReturnPressed: win.togglePickerEntry(modelData)
                                            Keys.onEnterPressed: win.togglePickerEntry(modelData)
                                            Rectangle {
                                                anchors.fill: parent
                                                radius: 8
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
                                                anchors.leftMargin: 8
                                                anchors.rightMargin: 8
                                                spacing: 10
                                                Item {
                                                    width: 18
                                                    height: 18
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    Rectangle {
                                                        visible: !modelData.isDir
                                                        anchors.fill: parent
                                                        radius: 5
                                                        color: pickerEntry.selected ? FinnTheme.accent : "transparent"
                                                        border.color: pickerEntry.selected ? FinnTheme.accent : FinnTheme.hair
                                                        border.width: 1
                                                        FinnIcon {
                                                            anchors.centerIn: parent
                                                            visible: pickerEntry.selected
                                                            name: "check"
                                                            size: 11
                                                            tint: FinnTheme.fill
                                                        }
                                                    }
                                                }
                                                FinnSquircle {
                                                    width: 28
                                                    height: 28
                                                    radius: 8
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    color: FinnTheme.withAlpha(FinnTheme.accent, FinnTheme.dark ? 0.20 : 0.10)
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
                                                    font.family: FinnTheme.fontFamily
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
                                                        font.family: FinnTheme.fontFamily
                                                        font.pixelSize: 11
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
                                font.family: FinnTheme.fontFamily
                                font.pixelSize: 12
                                wrapMode: Text.Wrap
                            }
                        }
                    }

                    Item {
                        id: pickerFooter
                        width: parent.width
                        height: 34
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
                            font.family: FinnTheme.fontFamily
                            font.pixelSize: 11
                            elide: Text.ElideMiddle
                        }
                        Row {
                            id: pickerFooterButtons
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 8
                            FinnButton {
                                text: win.tr("Abbrechen", "Cancel")
                                height: 34
                                implicitHeight: 34
                                onClicked: win.closePicker()
                            }
                            FinnButton {
                                text: win.pickerFolderMode
                                    ? win.tr("Ordner hinzufügen", "Add folder")
                                    : win.tr("Hinzufügen", "Add")
                                variant: "primary"
                                height: 34
                                implicitHeight: 34
                                enabled: win.pickerFolderMode
                                    ? win.pickerPath.length > 0
                                    : win.pickerSelectedCount() > 0
                                onClicked: win.confirmPicker()
                            }
                        }
                    }
                }
            }

            // Relay confirmation
            FinnGlassPanel {
                visible: Ctrl.relayPromptVisible
                anchors.centerIn: parent
                width: Math.min(420, parent.width - 40)
                height: relayCol.implicitHeight + 40
                radius: 20
                fillColor: win.popupFill
                borderColor: FinnTheme.dark ? FinnTheme.withAlpha("#FFFFFF", 0.16) : FinnTheme.withAlpha("#000000", 0.08)
                borderWidth: 1
                outerShadow: true
                backdropBlur: false

                MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }

                Column {
                    id: relayCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 20
                    spacing: 14
                    ModalHeader {
                        heading: win.tr("Über Relay senden?", "Send via relay?")
                        onClosed: Ctrl.cancelRelaySend()
                    }
                    Text {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: win.tr("Dieses Gerät ist nicht direkt erreichbar. Die Übertragung kann verschlüsselt über Relays laufen. Langsamer; Relays sehen Zeitpunkt und Datenmenge, nicht den Inhalt.",
                                     "This device is not reachable directly. The transfer can run encrypted through relays. Slower; relays see timing and size, not content.")
                        color: FinnTheme.dim
                        font.family: FinnTheme.fontFamily
                        font.pixelSize: 12
                        wrapMode: Text.Wrap
                    }
                    Text {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: (Ctrl.relayPrompt.name || "") + " · " + (Ctrl.relayPrompt.files || 0) + " " +
                              win.tr("Datei(en)", "file(s)") + ", " + (Ctrl.relayPrompt.totalSize || "")
                        color: FinnTheme.mute
                        font.family: FinnTheme.fontFamily
                        font.pixelSize: 12
                        wrapMode: Text.Wrap
                    }
                    Row {
                        width: parent.width
                        spacing: 8
                        FinnButton {
                            width: (parent.width - 8) / 2
                            height: 36
                            text: win.tr("Abbrechen", "Cancel")
                            onClicked: Ctrl.cancelRelaySend()
                        }
                        FinnButton {
                            width: (parent.width - 8) / 2
                            height: 36
                            text: win.tr("Über Relay senden", "Send via relay")
                            variant: "primary"
                            onClicked: Ctrl.confirmRelaySend()
                        }
                    }
                }
            }

            // Pairing overlay
            FinnGlassPanel {
                visible: win.pairingOpen
                anchors.centerIn: parent
                width: Math.min(420, parent.width - 40)
                height: pairCol.implicitHeight + 40
                radius: 20
                fillColor: win.popupFill
                borderColor: FinnTheme.dark ? FinnTheme.withAlpha("#FFFFFF", 0.16) : FinnTheme.withAlpha("#000000", 0.08)
                borderWidth: 1
                outerShadow: true
                backdropBlur: false

                MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }

                Column {
                    id: pairCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 20
                    spacing: 14

                    ModalHeader {
                        heading: win.pairingMode === "enter"
                            ? win.tr("Code eingeben", "Enter code")
                            : (win.pairingMode === "show"
                                ? win.tr("Code anzeigen", "Show code")
                                : win.tr("Gerät koppeln", "Pair device"))
                        onClosed: win.closePopups()
                    }

                    Row {
                        visible: Ctrl.pairingRequestName.length > 0
                        width: parent.width
                        spacing: 8
                        Text {
                            width: Math.max(0, parent.width - 170)
                            text: Ctrl.pairingRequestName + " " + win.tr("möchte koppeln", "wants to pair")
                            color: FinnTheme.ink
                            font.family: FinnTheme.fontFamily
                            font.pixelSize: 13
                            elide: Text.ElideRight
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        FinnButton {
                            text: win.tr("Ablehnen", "Decline")
                            implicitHeight: 28
                            onClicked: Ctrl.answerWirePairing(false)
                        }
                        FinnButton {
                            text: win.tr("Annehmen", "Accept")
                            variant: "primary"
                            implicitHeight: 28
                            onClicked: Ctrl.answerWirePairing(true)
                        }
                    }

                    Column {
                        visible: win.pairingMode === "choose" && !Ctrl.pairingActive
                        width: parent.width
                        spacing: 10
                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: win.tr("Beide Geräte müssen dieselbe FinnShare-Version verwenden.",
                                         "Both devices must run the same FinnShare version.")
                            color: FinnTheme.dim
                            font.family: FinnTheme.fontFamily
                            font.pixelSize: 12
                            wrapMode: Text.Wrap
                        }
                        Rectangle {
                            width: parent.width
                            height: 60
                            radius: 12
                            color: FinnTheme.surfaceInput
                            border.color: FinnTheme.hair
                            border.width: 1
                            Row {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 12
                                spacing: 12
                                FinnSquircle {
                                    width: 34
                                    height: 34
                                    radius: 9
                                    anchors.verticalCenter: parent.verticalCenter
                                    color: FinnTheme.withAlpha(FinnTheme.accent, FinnTheme.dark ? 0.22 : 0.12)
                                    borderWidth: 0
                                    FinnIcon { anchors.centerIn: parent; name: "grid"; size: 17; tint: FinnTheme.accent }
                                }
                                Column {
                                    width: Math.max(0, parent.width - 34 - 34 - 20)
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 2
                                    Text {
                                        text: win.tr("Code anzeigen", "Show code")
                                        color: FinnTheme.ink
                                        font.family: FinnTheme.fontFamily
                                        font.pixelSize: 13
                                        font.weight: Font.Medium
                                    }
                                    Text {
                                        width: parent.width
                                        text: win.tr("Anderes Gerät scannt QR oder gibt den Code ein",
                                                     "Other device scans the QR or enters the code")
                                        color: FinnTheme.mute
                                        font.family: FinnTheme.fontFamily
                                        font.pixelSize: 11
                                        elide: Text.ElideRight
                                    }
                                }
                                FinnIcon {
                                    name: "chevron-right"
                                    size: 14
                                    tint: FinnTheme.mute
                                    anchors.verticalCenter: parent.verticalCenter
                                }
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
                        Rectangle {
                            width: parent.width
                            height: 60
                            radius: 12
                            color: FinnTheme.surfaceInput
                            border.color: FinnTheme.hair
                            border.width: 1
                            Row {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 12
                                spacing: 12
                                FinnSquircle {
                                    width: 34
                                    height: 34
                                    radius: 9
                                    anchors.verticalCenter: parent.verticalCenter
                                    color: FinnTheme.withAlpha(FinnTheme.accent, FinnTheme.dark ? 0.22 : 0.12)
                                    borderWidth: 0
                                    FinnIcon { anchors.centerIn: parent; name: "keyboard"; size: 17; tint: FinnTheme.accent }
                                }
                                Column {
                                    width: Math.max(0, parent.width - 34 - 34 - 20)
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 2
                                    Text {
                                        text: win.tr("Code eingeben", "Enter code")
                                        color: FinnTheme.ink
                                        font.family: FinnTheme.fontFamily
                                        font.pixelSize: 13
                                        font.weight: Font.Medium
                                    }
                                    Text {
                                        width: parent.width
                                        text: win.tr("6-stelligen Code vom anderen Gerät eintippen",
                                                     "Type the 6-digit code from the other device")
                                        color: FinnTheme.mute
                                        font.family: FinnTheme.fontFamily
                                        font.pixelSize: 11
                                        elide: Text.ElideRight
                                    }
                                }
                                FinnIcon {
                                    name: "chevron-right"
                                    size: 14
                                    tint: FinnTheme.mute
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    win.pairingMode = "enter"
                                    win.joinCode = ""
                                }
                            }
                        }
                    }

                    Column {
                        visible: win.pairingMode === "show"
                        width: parent.width
                        spacing: 12
                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: win.tr("Auf dem anderen Gerät eingeben oder QR scannen.",
                                         "Enter on the other device or scan the QR.")
                            color: FinnTheme.dim
                            font.family: FinnTheme.fontFamily
                            font.pixelSize: 12
                            wrapMode: Text.Wrap
                        }
                        QrTile {
                            visible: Ctrl.pairingQr.length > 0
                            anchors.horizontalCenter: parent.horizontalCenter
                            source: Ctrl.pairingQr
                            qrSize: 150
                        }
                        Text {
                            visible: Ctrl.pairingCode.length >= 6
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: Ctrl.pairingCode.length >= 6
                                ? Ctrl.pairingCode.substring(0, 3) + " " + Ctrl.pairingCode.substring(3)
                                : Ctrl.pairingCode
                            color: FinnTheme.ink
                            font.family: FinnTheme.fontFamily
                            font.pixelSize: 30
                            font.weight: Font.DemiBold
                            font.letterSpacing: 1.2
                        }
                        Text {
                            visible: (Ctrl.pairingStatus.length > 0 && Ctrl.pairingStatus !== "Code auf dem anderen Gerät eingeben.") ||
                                     (Ctrl.lastMessage || "").length > 0
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: (Ctrl.pairingStatus.length > 0 && Ctrl.pairingStatus !== "Code auf dem anderen Gerät eingeben.")
                                ? win.pairingStatusText(Ctrl.pairingStatus)
                                : win.pairingStatusText(Ctrl.lastMessage)
                            color: FinnTheme.mute
                            font.family: FinnTheme.fontFamily
                            font.pixelSize: 12
                            wrapMode: Text.Wrap
                        }
                        Row {
                            width: parent.width
                            spacing: 8
                            FinnButton {
                                width: (parent.width - 8) / 2
                                height: 34
                                text: win.tr("Neuer Code", "New code")
                                onClicked: Ctrl.startWirePairing()
                            }
                            FinnButton {
                                width: (parent.width - 8) / 2
                                height: 34
                                text: win.tr("Fertig", "Done")
                                variant: "primary"
                                onClicked: {
                                    win.closePairing()
                                    Ctrl.cancelWirePairing()
                                }
                            }
                        }
                    }

                    Column {
                        visible: win.pairingMode === "enter"
                        width: parent.width
                        spacing: 12
                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: win.tr("Gib den 6-stelligen Code des anderen Geräts ein.",
                                         "Enter the 6-digit code from the other device.")
                            color: FinnTheme.dim
                            font.family: FinnTheme.fontFamily
                            font.pixelSize: 12
                            wrapMode: Text.Wrap
                        }
                        Item {
                            width: 6 * 46 + 5 * 8
                            height: 54
                            anchors.horizontalCenter: parent.horizontalCenter
                            Row {
                                id: codeSlots
                                spacing: 8
                                Repeater {
                                    model: 6
                                    delegate: Rectangle {
                                        readonly property bool active: index === Math.min(5, win.joinCode.length)
                                        width: 46
                                        height: 54
                                        radius: 9
                                        color: active ? FinnTheme.tile : FinnTheme.surfaceInput
                                        border.color: active ? FinnTheme.accent : FinnTheme.hair
                                        border.width: active ? 1.5 : 1
                                        Text {
                                            anchors.centerIn: parent
                                            text: win.joinCode.length > index ? win.joinCode.charAt(index) : ""
                                            color: FinnTheme.ink
                                            font.family: FinnTheme.fontFamily
                                            font.pixelSize: 22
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
                            visible: Ctrl.pairingStatus.length > 0 && Ctrl.pairingStatus !== "Code auf dem anderen Gerät eingeben."
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: win.pairingStatusText(Ctrl.pairingStatus)
                            color: FinnTheme.mute
                            font.family: FinnTheme.fontFamily
                            font.pixelSize: 12
                            wrapMode: Text.Wrap
                        }
                        Row {
                            width: parent.width
                            spacing: 8
                            FinnButton {
                                width: (parent.width - 8) / 2
                                height: 34
                                text: win.tr("Zurück", "Back")
                                onClicked: {
                                    win.joinCode = ""
                                    win.pairingMode = "choose"
                                    Ctrl.cancelWirePairing()
                                }
                            }
                            FinnButton {
                                width: (parent.width - 8) / 2
                                height: 34
                                text: win.tr("Verbinden", "Connect")
                                variant: "primary"
                                enabled: win.joinCode.length === 6
                                onClicked: Ctrl.joinWirePairing(win.joinCode)
                            }
                        }
                    }
                }
            }

            // Browser share
            FinnGlassPanel {
                visible: win.browserPopupVisible
                anchors.centerIn: parent
                width: Math.min(420, parent.width - 40)
                height: browserCol.implicitHeight + 40
                radius: 20
                fillColor: win.popupFill
                borderColor: FinnTheme.dark ? FinnTheme.withAlpha("#FFFFFF", 0.16) : FinnTheme.withAlpha("#000000", 0.08)
                borderWidth: 1
                outerShadow: true
                backdropBlur: false

                MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }

                Column {
                    id: browserCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 20
                    spacing: 14
                    ModalHeader {
                        heading: win.tr("Im Browser teilen", "Share in browser")
                        onClosed: win.browserOpen = false
                    }
                    Text {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: win.tr("Scanne den QR-Code oder öffne den Link und gib den Zugangscode ein.",
                                     "Scan the QR code or open the link and enter the access code.")
                        color: FinnTheme.dim
                        font.family: FinnTheme.fontFamily
                        font.pixelSize: 12
                        wrapMode: Text.Wrap
                    }
                    QrTile {
                        visible: win.browserQrSource().length > 0
                        anchors.horizontalCenter: parent.horizontalCenter
                        source: win.browserQrSource()
                        qrSize: 150
                    }
                    Rectangle {
                        width: parent.width
                        height: 38
                        radius: 10
                        color: FinnTheme.surfaceInput
                        border.color: FinnTheme.hair
                        border.width: 1
                        Row {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 8
                            FinnIcon {
                                name: "internet"
                                size: 15
                                tint: FinnTheme.dim
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            Text {
                                width: parent.width - 22
                                text: Ctrl.browserShare.url || ""
                                color: FinnTheme.ink
                                font.family: FinnTheme.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.Medium
                                elide: Text.ElideRight
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }
                    }
                    Text {
                        visible: (Ctrl.browserShare.pin || "").length > 0
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: win.tr("Zugangscode", "Access code")
                        color: FinnTheme.dim
                        font.family: FinnTheme.fontFamily
                        font.pixelSize: 11
                    }
                    Text {
                        visible: (Ctrl.browserShare.pin || "").length > 0
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: Ctrl.browserShare.pin || ""
                        color: FinnTheme.ink
                        font.family: FinnTheme.fontFamily
                        font.pixelSize: 30
                        font.weight: Font.DemiBold
                        font.letterSpacing: 1.5
                    }
                    Text {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: win.tr("Gültig nur für diese Übertragung.", "Valid for this transfer only.")
                        color: FinnTheme.mute
                        font.family: FinnTheme.fontFamily
                        font.pixelSize: 11
                    }
                    Row {
                        width: parent.width
                        spacing: 8
                        FinnButton {
                            width: (parent.width - 8) / 2
                            height: 34
                            text: win.tr("Beenden", "Stop")
                            onClicked: {
                                Ctrl.stopBrowserShare()
                                win.browserOpen = false
                            }
                        }
                        FinnButton {
                            width: (parent.width - 8) / 2
                            height: 34
                            text: win.tr("Fertig", "Done")
                            variant: "primary"
                            onClicked: win.browserOpen = false
                        }
                    }
                }
            }

            // Quick Share QR
            FinnGlassPanel {
                visible: Ctrl.qrSendActive
                anchors.centerIn: parent
                width: Math.min(420, parent.width - 40)
                height: qrCol.implicitHeight + 40
                radius: 20
                fillColor: win.popupFill
                borderColor: FinnTheme.dark ? FinnTheme.withAlpha("#FFFFFF", 0.16) : FinnTheme.withAlpha("#000000", 0.08)
                borderWidth: 1
                outerShadow: true
                backdropBlur: false

                MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }

                Column {
                    id: qrCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 20
                    spacing: 14
                    ModalHeader {
                        heading: win.tr("Quick Share per QR-Code", "Quick Share via QR")
                        onClosed: Ctrl.cancelQuickShareQr()
                    }
                    QrTile {
                        visible: Ctrl.qrSendImage.length > 0
                        anchors.horizontalCenter: parent.horizontalCenter
                        source: Ctrl.qrSendImage
                        qrSize: 164
                    }
                    Text {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: win.tr("Mit der Kamera des Android- oder Samsung-Geräts scannen. Der Code ist nur kurz gültig.",
                                     "Scan with the camera on the Android or Samsung device. The code is valid for a short time.")
                        color: FinnTheme.dim
                        font.family: FinnTheme.fontFamily
                        font.pixelSize: 12
                        wrapMode: Text.Wrap
                    }
                    Row {
                        width: parent.width
                        spacing: 8
                        FinnButton {
                            width: (parent.width - 8) / 2
                            height: 34
                            text: win.tr("Abbrechen", "Cancel")
                            onClicked: Ctrl.cancelQuickShareQr()
                        }
                        FinnButton {
                            width: (parent.width - 8) / 2
                            height: 34
                            text: win.tr("Fertig", "Done")
                            variant: "primary"
                            onClicked: Ctrl.cancelQuickShareQr()
                        }
                    }
                }
            }
        }
    }

    // ---- Background transfer progress window ---------------------------
    Window {
        id: progressWindow
        width: 460
        height: 212
        visible: !win.visible && Ctrl.activeTransfers && progressWindow.job !== null
        transientParent: null
        flags: Qt.Window | Qt.FramelessWindowHint
        color: "transparent"
        title: "FinnShare"
        x: win.x + win.width - width - 12
        y: win.y + win.height - height - 12

        readonly property var job: win.activeJob()

        FinnGlassPanel {
            anchors.fill: parent
            anchors.margins: 16
            radius: 20
            fillColor: win.popupFill
            borderColor: FinnTheme.dark ? FinnTheme.withAlpha("#FFFFFF", 0.16) : FinnTheme.withAlpha("#000000", 0.08)
            borderWidth: 1
            outerShadow: true
            backdropBlur: false

            MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }

            Column {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.margins: 22
                spacing: 14

                Row {
                    width: parent.width
                    height: 44
                    spacing: 12
                    FinnSquircle {
                        width: 42
                        height: 42
                        radius: 21
                        anchors.verticalCenter: parent.verticalCenter
                        color: FinnTheme.withAlpha(FinnTheme.accent, FinnTheme.dark ? 0.22 : 0.12)
                        borderWidth: 0
                        FinnIcon {
                            anchors.centerIn: parent
                            name: "smartphone"
                            size: 19
                            tint: FinnTheme.accent
                        }
                    }
                    Column {
                        width: Math.max(0, parent.width - 42 - progressPct.width - 36)
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 3
                        Text {
                            width: parent.width
                            text: progressWindow.job
                                ? (progressWindow.job.state === "waiting"
                                    ? win.tr("Wartet auf " + (progressWindow.job.to || "Gerät"),
                                             "Waiting for " + (progressWindow.job.to || "device"))
                                    : win.tr("An " + (progressWindow.job.to || "Gerät"),
                                             "Sending to " + (progressWindow.job.to || "device")))
                                : ""
                            color: FinnTheme.ink
                            font.family: FinnTheme.fontFamily
                            font.pixelSize: 14
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }
                        Text {
                            width: parent.width
                            text: progressWindow.job ? ((progressWindow.job.items || []).join(", ")) : ""
                            color: FinnTheme.dim
                            font.family: FinnTheme.fontFamily
                            font.pixelSize: 12
                            elide: Text.ElideRight
                        }
                    }
                    Text {
                        id: progressPct
                        anchors.verticalCenter: parent.verticalCenter
                        text: Math.round(win.jobProgress(progressWindow.job) * 100) + " %"
                        color: FinnTheme.accent
                        font.family: FinnTheme.fontFamily
                        font.pixelSize: 24
                        font.weight: Font.DemiBold
                    }
                }

                Rectangle {
                    width: parent.width
                    height: 8
                    radius: 4
                    color: FinnTheme.surfaceInput
                    Rectangle {
                        width: parent.width * win.jobProgress(progressWindow.job)
                        height: parent.height
                        radius: 4
                        color: FinnTheme.accent
                    }
                }

                Row {
                    width: parent.width
                    spacing: 8
                    Text {
                        width: Math.max(0, parent.width - progressCancel.width - 8)
                        anchors.verticalCenter: parent.verticalCenter
                        text: progressWindow.job ? (progressWindow.job.progressText || "") : ""
                        color: FinnTheme.dim
                        font.family: FinnTheme.fontFamily
                        font.pixelSize: 12
                        elide: Text.ElideRight
                    }
                    FinnButton {
                        id: progressCancel
                        visible: progressWindow.job &&
                            (progressWindow.job.state === "running" || progressWindow.job.state === "waiting")
                        text: win.tr("Abbrechen", "Cancel")
                        implicitHeight: 28
                        onClicked: if (progressWindow.job) Ctrl.cancelJob(progressWindow.job.id)
                    }
                }
            }
        }
    }

    // ---- Completion notification ---------------------------------------
    Window {
        id: noticeWindow
        width: 480
        height: 112
        visible: win.noticeVisible
        transientParent: null
        flags: Qt.Window | Qt.FramelessWindowHint
        color: "transparent"
        title: "FinnShare"
        x: win.x + win.width - width - 8
        y: win.y + 8

        FinnGlassPanel {
            anchors.fill: parent
            anchors.margins: 16
            radius: 20
            fillColor: win.popupFill
            borderColor: FinnTheme.dark ? FinnTheme.withAlpha("#FFFFFF", 0.16) : FinnTheme.withAlpha("#000000", 0.08)
            borderWidth: 1
            outerShadow: true
            backdropBlur: false

            MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }

            Row {
                anchors.fill: parent
                anchors.leftMargin: 18
                anchors.rightMargin: 12
                spacing: 12
                FinnSquircle {
                    width: 40
                    height: 40
                    radius: 12
                    anchors.verticalCenter: parent.verticalCenter
                    color: FinnTheme.withAlpha(win.noticeTone === "danger" ? FinnTheme.danger : FinnTheme.success,
                                               FinnTheme.dark ? 0.20 : 0.12)
                    borderWidth: 0
                    FinnIcon {
                        anchors.centerIn: parent
                        name: win.noticeTone === "danger" ? "x" : "check"
                        size: 19
                        tint: win.noticeTone === "danger" ? FinnTheme.danger : FinnTheme.success
                    }
                }
                Column {
                    width: Math.max(0, parent.width - 40 - noticeClose.width - 24)
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2
                    Text {
                        width: parent.width
                        text: win.noticeTitle
                        color: FinnTheme.ink
                        font.family: FinnTheme.fontFamily
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }
                    Text {
                        width: parent.width
                        text: win.noticeBody
                        color: FinnTheme.dim
                        font.family: FinnTheme.fontFamily
                        font.pixelSize: 12
                        elide: Text.ElideRight
                    }
                }
                FinnIconButton {
                    id: noticeClose
                    iconName: "x"
                    buttonSize: 28
                    iconSize: 13
                    anchors.verticalCenter: parent.verticalCenter
                    tooltipText: win.tr("Schließen", "Close")
                    onClicked: win.noticeVisible = false
                }
            }
        }
    }

    // ---- Incoming offer window (independent from the main window) -----
    Window {
        id: offerWindow
        width: 500
        height: Math.min(700, offerCol.implicitHeight + 72)
        visible: Ctrl.offers.length > 0
        transientParent: null
        flags: Qt.Window | Qt.FramelessWindowHint
        color: "transparent"
        title: "FinnShare"

        readonly property var offer: Ctrl.offers.length > 0 ? Ctrl.offers[0] : null

        onVisibleChanged: if (visible && offer) {
            win.offerSelection = ({})
            win.lastOfferId = offer.id
        }
        Connections {
            target: Ctrl
            function onChanged() {
                if (offerWindow.offer && offerWindow.offer.id !== win.lastOfferId) {
                    win.offerSelection = ({})
                    win.lastOfferId = offerWindow.offer.id
                }
            }
        }

        FinnGlassPanel {
            anchors.fill: parent
            anchors.margins: 16
            radius: 20
            fillColor: win.popupFill
            borderColor: FinnTheme.dark ? FinnTheme.withAlpha("#FFFFFF", 0.16) : FinnTheme.withAlpha("#000000", 0.08)
            borderWidth: 1
            outerShadow: true
            backdropBlur: false

            MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }

            Column {
                id: offerCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 20
                spacing: 12

                Row {
                    width: parent.width
                    spacing: 12
                    FinnSquircle {
                        width: 40
                        height: 40
                        radius: 12
                        anchors.verticalCenter: parent.verticalCenter
                        color: FinnTheme.withAlpha(FinnTheme.accent, FinnTheme.dark ? 0.22 : 0.12)
                        borderWidth: 0
                        FinnIcon {
                            anchors.centerIn: parent
                            name: "download"
                            size: 19
                            tint: FinnTheme.accent
                        }
                    }
                    Column {
                        width: Math.max(0, parent.width - 40 - offerClose.width - 24)
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        Text {
                            width: parent.width
                            text: offerWindow.offer
                                ? win.tr((offerWindow.offer.from || "Gerät") + " möchte Dateien senden",
                                         (offerWindow.offer.from || "Device") + " wants to send files")
                                : ""
                            color: FinnTheme.ink
                            font.family: FinnTheme.fontFamily
                            font.pixelSize: 14
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }
                        Text {
                            width: parent.width
                            text: offerWindow.offer
                                ? (offerWindow.offer.protocolLabel + " · " +
                                   win.fileCountLabel(offerWindow.offer.files ? offerWindow.offer.files.length : 0) +
                                   " · " + (offerWindow.offer.totalSizeText || ""))
                                : ""
                            color: FinnTheme.dim
                            font.family: FinnTheme.fontFamily
                            font.pixelSize: 12
                            elide: Text.ElideRight
                        }
                    }
                    FinnIconButton {
                        id: offerClose
                        iconName: "x"
                        buttonSize: 28
                        iconSize: 13
                        anchors.verticalCenter: parent.verticalCenter
                        tooltipText: win.tr("Ablehnen", "Decline")
                        onClicked: if (offerWindow.offer) Ctrl.answerOffer(offerWindow.offer.id, false, [])
                    }
                }

                Rectangle { width: parent.width; height: 1; color: FinnTheme.hair }

                Flickable {
                    width: parent.width
                    height: Math.min(240, offerFileList.implicitHeight)
                    contentHeight: offerFileList.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    Column {
                        id: offerFileList
                        width: parent.width
                        Repeater {
                            model: offerWindow.offer ? offerWindow.offer.files : []
                            delegate: Row {
                                width: offerFileList.width
                                height: 42
                                spacing: 10
                                Rectangle {
                                    width: 20
                                    height: 20
                                    radius: 6
                                    anchors.verticalCenter: parent.verticalCenter
                                    color: win.offerSelection[modelData.id] !== false ? FinnTheme.accent : FinnTheme.tile
                                    border.color: win.offerSelection[modelData.id] !== false ? FinnTheme.accent : FinnTheme.hair
                                    border.width: 1
                                    FinnIcon {
                                        visible: parent.color === FinnTheme.accent
                                        anchors.centerIn: parent
                                        name: "check"
                                        size: 12
                                        tint: "#FFFFFF"
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: win.toggleOfferFile(modelData.id, win.offerSelection[modelData.id] === false)
                                    }
                                }
                                FinnIcon {
                                    name: "file-text"
                                    size: 15
                                    tint: FinnTheme.dim
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                                Text {
                                    width: Math.max(0, parent.width - 150)
                                    text: modelData.name || ""
                                    color: FinnTheme.ink
                                    font.family: FinnTheme.fontFamily
                                    font.pixelSize: 12
                                    elide: Text.ElideRight
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                                Text {
                                    width: 80
                                    horizontalAlignment: Text.AlignRight
                                    text: modelData.sizeText || ""
                                    color: FinnTheme.mute
                                    font.family: FinnTheme.fontFamily
                                    font.pixelSize: 11
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }
                        }
                    }
                }

                Text {
                    visible: offerWindow.offer && offerWindow.offer.partialAllowed
                    width: parent.width
                    text: win.tr("Du kannst auch nur einzelne Dateien annehmen.", "You can also accept only some files.")
                    color: FinnTheme.dim
                    font.family: FinnTheme.fontFamily
                    font.pixelSize: 11
                    wrapMode: Text.Wrap
                }
                Text {
                    width: parent.width
                    text: win.tr("Speichert in " + ((offerWindow.offer && offerWindow.offer.downloadDir) || "Downloads/FinnShare"),
                                 "Saves to " + ((offerWindow.offer && offerWindow.offer.downloadDir) || "Downloads/FinnShare"))
                    color: FinnTheme.mute
                    font.family: FinnTheme.fontFamily
                    font.pixelSize: 11
                    elide: Text.ElideRight
                }

                Row {
                    width: parent.width
                    spacing: 8
                    Item { width: Math.max(0, parent.width - 232); height: 1 }
                    FinnButton {
                        width: 108
                        height: 34
                        text: win.tr("Ablehnen", "Decline")
                        onClicked: if (offerWindow.offer) Ctrl.answerOffer(offerWindow.offer.id, false, [])
                    }
                    FinnButton {
                        width: 116
                        height: 34
                        text: win.tr("Annehmen", "Accept")
                        variant: "primary"
                        onClicked: if (offerWindow.offer) Ctrl.answerOffer(offerWindow.offer.id, true, win.selectedOfferIds(offerWindow.offer))
                    }
                }
            }
        }
    }
}
